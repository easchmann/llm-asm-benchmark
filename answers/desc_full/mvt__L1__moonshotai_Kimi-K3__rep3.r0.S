/* mvt.S
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]
 *   x2[i] += sum_j A[j*n + i] * y_2[j]
 *
 * GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX only (no AVX-512).
 */

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	push	%rbx

	mov	%rdi, %rbx
	and	$-4, %rbx		/* rbx = n4 = n rounded down to multiple of 4 */

	/* ----------------------------------------------------------
	 * Part 1: x1[i] += dot( row i of A, y_1 )
	 * ---------------------------------------------------------- */
	xor	%r10d, %r10d		/* r10 = i = 0 */
.Lp1_i:
	cmp	%rdi, %r10
	jge	.Lp1_done

	mov	%r10, %rax
	imul	%rdi, %rax		/* rax = i * n */
	lea	(%r9,%rax,8), %r11	/* r11 = &A[i*n] */

	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator = 0 */
	xor	%eax, %eax		/* rax = j = 0 */

.Lp1_vec:
	cmp	%rbx, %rax
	jge	.Lp1_hsum
	vmovupd	(%r11,%rax,8), %ymm1	/* A[i][j..j+3] */
	vmulpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %rax
	jmp	.Lp1_vec

.Lp1_hsum:
	vextractf128 $1, %ymm0, %xmm1	/* reduce 4 lanes to one scalar */
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lp1_scalar:				/* remaining n mod 4 elements */
	cmp	%rdi, %rax
	jge	.Lp1_store
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$1, %rax
	jmp	.Lp1_scalar

.Lp1_store:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	/* add initial x1[i] */
	vmovsd	%xmm0, (%rsi,%r10,8)
	add	$1, %r10
	jmp	.Lp1_i
.Lp1_done:

	/* ----------------------------------------------------------
	 * Part 2: x2[i] += sum_j A[j][i] * y_2[j]
	 * Walk down the rows j; for each row, add y_2[j] * A[j][:]
	 * to the vector x2[:].
	 * ---------------------------------------------------------- */
	xor	%r10d, %r10d		/* r10 = j = 0 */
.Lp2_j:
	cmp	%rdi, %r10
	jge	.Lp2_done

	mov	%r10, %rax
	imul	%rdi, %rax
	lea	(%r9,%rax,8), %r11	/* r11 = &A[j*n] */

	vbroadcastsd (%r8,%r10,8), %ymm0	/* ymm0 = y_2[j] in all lanes */

	xor	%eax, %eax		/* rax = i = 0 */

.Lp2_vec:
	cmp	%rbx, %rax
	jge	.Lp2_scalar
	vmovupd	(%rdx,%rax,8), %ymm1	/* x2[i..i+3] */
	vmulpd	(%r11,%rax,8), %ymm0, %ymm2	/* y_2[j] * A[j][i..i+3] */
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	add	$4, %rax
	jmp	.Lp2_vec

.Lp2_scalar:				/* remaining n mod 4 columns */
	cmp	%rdi, %rax
	jge	.Lp2_next
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	(%r11,%rax,8), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	add	$1, %rax
	jmp	.Lp2_scalar

.Lp2_next:
	add	$1, %r10
	jmp	.Lp2_j
.Lp2_done:

	vzeroupper
	pop	%rbx
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
