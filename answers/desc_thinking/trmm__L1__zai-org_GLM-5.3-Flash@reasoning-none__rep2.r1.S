/*
 * call-id: 016144
 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A: m x m, row-major, unit lower triangular; entries on and above the
 *    diagonal hold garbage and are never read.
 * B: m x n, row-major, overwritten in place with
 *
 *     B[i][j] <- alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * with i ascending and k ascending, exactly as in the definition, and
 * each element computed by the very same mul/add sequence as the scalar
 * reference (results are bit-for-bit identical).
 *
 * In-place schedule (rows k > i are read as sources strictly before they
 * are written, hence all source values are the original ones):
 *
 *     for i = 0 .. m-1:
 *         for k = i+1 .. m-1:   row_i += A[k][i] * row_k
 *         row_i *= alpha
 *
 * The row axpy is vectorized with AVX (4 doubles per instruction),
 * unrolled 8-wide with 4-wide and scalar tails.  AVX2 is used only for
 * the register-source form of vbroadcastsd.  No AVX-512, no calls.
 */

	.text
	.globl	trmm
	.type	trmm,@function
	.p2align 4
trmm:
	/* Save callee-saved registers used below. */
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	/* rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */

	mov	%rsi, %r12
	shl	$3, %r12		/* r12 = n*8 : bytes per row of B           */
	mov	%rdi, %r10
	shl	$3, %r10		/* r10 = m*8 : bytes per row of A (stride)  */

	mov	%rdx, %r14		/* r14 = &A[i][i], first = &A[0][0]         */
	mov	%rdi, %rsi		/* rsi = m  (row counter, counts down)      */
	mov	%rcx, %rbx		/* rbx = &B[i][0], first = &B[0][0]         */

	vbroadcastsd %xmm0, %ymm15 /* ymm15 = alpha in all lanes             */

	mov	%rdi, %rax
	imul	%r12, %rax		/* rax = m * (n*8)                          */
	lea	(%rbx,%rax), %r11	/* r11 = one row past the last row of B     */

	.p2align 4
.Lrow_loop:
	lea	(%rbx,%r12), %rdi	/* rdi = end of the current B row           */
	lea	(%rbx,%r12), %r13	/* r13 = &B[i+1][0] : first source row      */
	mov	%r14, %rdx
	add	%r10, %rdx		/* rdx = &A[i+1][i]                         */

	.p2align 4
.Lk_loop:
	cmp	%r11, %r13		/* all source rows for this i done?         */
	jae	.Lscale_row
	vbroadcastsd (%rdx), %ymm1 /* ymm1 = A[k][i]                          */
	add	%r10, %rdx		/* advance to &A[k+1][i]                    */
	mov	%rbx, %rax		/* rax = dst cursor (current B row)         */
	mov	%r13, %r9		/* r9  = src cursor (row k)                 */
	add	%r12, %r13		/* advance source-row base for next k       */

	/* ---- row_i += A[k][i] * row_k : 8 doubles per iteration ---- */
.Laxpy8:
	lea	64(%rax), %r8
	cmp	%rdi, %r8
	ja	.Laxpy4
	vmovupd	(%rax), %ymm2		/* ymm2/3 = B[i][j..]  (destination)        */
	vmovupd	32(%rax), %ymm3
	vmovupd	(%r9), %ymm4		/* ymm4/5 = B[k][j..]  (source)             */
	vmovupd	32(%r9), %ymm5
	vmulpd	%ymm1, %ymm4, %ymm4	/* ymm4 = A[k][i] * B[k][j..]               */
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2	/* ymm2 = B[i][j..] + A[k][i]*B[k][j..]     */
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm2, (%rax)
	vmovupd	%ymm3, 32(%rax)
	add	$64, %r9
	mov	%r8, %rax
	jmp	.Laxpy8

	/* ---- 4 doubles per iteration ---- */
.Laxpy4:
	lea	32(%rax), %r8
	cmp	%rdi, %r8
	ja	.Laxpy1
	vmovupd	(%rax), %ymm2
	vmovupd	(%r9), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	add	$32, %r9
	mov	%r8, %rax
	jmp	.Laxpy4

	/* ---- remaining 1..3 doubles ---- */
.Laxpy1:
	cmp	%rdi, %rax
	jae	.Lk_loop
	vmovsd	(%rax), %xmm2
	vmovsd	(%r9), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	/* xmm3 = A[k][i] * B[k][j]                 */
	vaddsd	%xmm3, %xmm2, %xmm2	/* xmm2 = B[i][j] + ...                     */
	vmovsd	%xmm2, (%rax)
	add	$8, %rax
	add	$8, %r9
	jmp	.Laxpy1

.Lscale_row:
	/* ---- row_i *= alpha ---- */
	mov	%rbx, %rax		/* rdi (end of row) is still valid here     */
	.p2align 4
.Lscale8:
	lea	64(%rax), %r8
	cmp	%rdi, %r8
	ja	.Lscale4
	vmovupd	(%rax), %ymm2
	vmovupd	32(%rax), %ymm3
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm2, (%rax)
	vmovupd	%ymm3, 32(%rax)
	mov	%r8, %rax
	jmp	.Lscale8

.Lscale4:
	lea	32(%rax), %r8
	cmp	%rdi, %r8
	ja	.Lscale1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	mov	%r8, %rax
	jmp	.Lscale4

.Lscale1:
	cmp	%rdi, %rax
	jae	.Lrow_done
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	add	$8, %rax
	jmp	.Lscale1

.Lrow_done:
	add	%r12, %rbx		/* advance to the next B row                */
	add	%r10, %r14		/* &A[i][i] -> ...                          */
	add	$8, %r14		/*          ... &A[i+1][i+1]                */
	dec	%rsi
	jnz	.Lrow_loop

.Ldone:
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	vzeroupper
	ret

	.size	trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
