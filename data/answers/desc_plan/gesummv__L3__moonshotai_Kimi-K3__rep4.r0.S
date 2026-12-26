/* gesummv: y = alpha*(A*x) + beta*(B*x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   %rdi  = n          %rsi = A        %rdx = B
 *   %rcx  = tmp        %r8  = x        %r9  = y
 *   %xmm0 = alpha      %xmm1 = beta
 *
 * Implementation notes:
 *   - Per row i: sumA = dot(A[i,:], x), sumB = dot(B[i,:], x),
 *     tmp[i] = sumA, y[i] = alpha*sumA + beta*sumB.
 *   - Both dot products are computed in one fused inner pass
 *     (two independent dependency chains, ymm2 for A, ymm3 for B),
 *     so each row of A and B is read exactly once.
 *   - 256-bit AVX vector body handles floor(n/4)*4 columns;
 *     a scalar VEX tail handles the remaining n%4 columns.
 *   - All loads are unaligned forms: no alignment assumptions.
 *   - No FMA (VEX-only), no AVX-512.
 *   - Floating-point sums are computed lane-parallel and folded
 *     horizontally, so results may differ from strict left-to-right
 *     C evaluation in the last ulp (inherent to vectorization).
 *   - %xmm0/%xmm1 (alpha/beta) are never written; only ymm2-ymm7
 *     are used by the vector code.
 *
 * Callee-saved register usage:
 *   %rbx = i (row index)          %r12 = current A row pointer
 *   %r13 = current B row pointer  %r14 = n*8 (row bytes / stride)
 *   %r15 = (n*8) & -32 (vector-loop byte limit)
 *   %rax = j*8, byte offset within the current row
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(%rdi,%rdi,0), %r14	/* %r14 = n           */
	shlq	$3, %r14		/* %r14 = n*8 bytes   */
	movq	%r14, %r15
	andq	$-32, %r15		/* %r15 = vector byte limit */

	movq	%rsi, %r12		/* row pointer for A  */
	movq	%rdx, %r13		/* row pointer for B  */
	xorl	%ebx, %ebx		/* i = 0              */

.Lrow_loop:
	cmpq	%rdi, %rbx
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	/* sumA = 0 (4 lanes) */
	vxorpd	%ymm3, %ymm3, %ymm3	/* sumB = 0 (4 lanes) */
	xorl	%eax, %eax		/* byte offset = 0    */

	/* vector body: 4 doubles per iteration */
.Lvec_loop:
	cmpq	%r15, %rax
	jge	.Lreduce
	vmovupd	(%r8,%rax), %ymm4	/* x[j..j+3]            */
	vmulpd	(%r12,%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	/* sumA += x * A[i,j..] */
	vmulpd	(%r13,%rax), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3	/* sumB += x * B[i,j..] */
	addq	$32, %rax
	jmp	.Lvec_loop

.Lreduce:
	/* horizontal fold of %ymm2 -> scalar in low double of %xmm2 */
	vextractf128 $1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	/* horizontal fold of %ymm3 -> scalar in low double of %xmm3 */
	vextractf128 $1, %ymm3, %xmm6
	vaddpd	%xmm6, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	/* scalar tail: n%4 remaining columns (0 to 3 iterations) */
.Ltail_loop:
	cmpq	%r14, %rax
	jge	.Lstore_row
	vmovsd	(%r8,%rax), %xmm4	/* x[j]               */
	vmulsd	(%r12,%rax), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	/* sumA += x[j]*A[i,j] */
	vmulsd	(%r13,%rax), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3	/* sumB += x[j]*B[i,j] */
	addq	$8, %rax
	jmp	.Ltail_loop

.Lstore_row:
	vmovsd	%xmm2, (%rcx,%rbx,8)	/* tmp[i] = sumA            */
	vmulsd	%xmm2, %xmm0, %xmm7	/* %xmm7 = alpha * sumA     */
	vmulsd	%xmm3, %xmm1, %xmm6	/* %xmm6 = beta  * sumB     */
	vaddsd	%xmm6, %xmm7, %xmm7	/* alpha*sumA + beta*sumB   */
	vmovsd	%xmm7, (%r9,%rbx,8)	/* y[i] = result            */

	addq	%r14, %r12		/* advance A to next row */
	addq	%r14, %r13		/* advance B to next row */
	incq	%rbx			/* i++                   */
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
