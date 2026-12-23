	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * Arguments:
	 *   rdi       = n
	 *   xmm0      = alpha
	 *   xmm1      = beta
	 *   rsi       = A
	 *   rdx       = u1
	 *   rcx       = v1
	 *   r8        = u2
	 *   r9        = v2
	 *   rbp+16    = w
	 *   rbp+24    = x
	 *   rbp+32    = y
	 *   rbp+40    = z
	 */
	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = original A */
	movq	16(%rbp), %r15		/* r15 = w */
	movq	24(%rbp), %r14		/* r14 = x */
	movq	32(%rbp), %rbx		/* rbx = y */

	/* Broadcast alpha into ymm15 and beta into ymm14. */
	vunpcklpd	%xmm0, %xmm0, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15
	vunpcklpd	%xmm1, %xmm1, %xmm14
	vinsertf128	$1, %xmm14, %ymm14, %ymm14

	/* r11 = n rounded down to a multiple of four. */
	movq	%r12, %r11
	andq	$-4, %r11

	/* Stage 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]. */
	movq	%r12, %rdi		/* row countdown */
	movq	%r13, %rsi		/* current A row */

.La_row:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%r8), %xmm3
	vunpcklpd	%xmm2, %xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2
	vunpcklpd	%xmm3, %xmm3, %xmm3
	vinsertf128	$1, %xmm3, %ymm3, %ymm3

	xorl	%r10d, %r10d		/* j = 0 */
	cmpq	%r11, %r10
	jae	.La_tail_check

.La_vector:
	vmovupd	(%rsi,%r10,8), %ymm4
	vmovupd	(%rcx,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%r10,8)

	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.La_vector

.La_tail_check:
	cmpq	%r12, %r10
	jae	.La_next_row

.La_tail:
	vmovsd	(%rsi,%r10,8), %xmm4
	vmovsd	(%rcx,%r10,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%r10,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)

	incq	%r10
	cmpq	%r12, %r10
	jb	.La_tail

.La_next_row:
	leaq	(%rsi,%r12,8), %rsi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rdi
	jne	.La_row

	/* Initialize the second stage with x[j] += z[j]. */
	movq	40(%rbp), %rdx		/* rdx = z */
	xorl	%r10d, %r10d
	cmpq	%r11, %r10
	jae	.Lxz_tail_check

.Lxz_vector:
	vmovupd	(%r14,%r10,8), %ymm4
	vmovupd	(%rdx,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%r10,8)

	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lxz_vector

.Lxz_tail_check:
	cmpq	%r12, %r10
	jae	.Lxz_done

.Lxz_tail:
	vmovsd	(%r14,%r10,8), %xmm4
	vmovsd	(%rdx,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%r10,8)

	incq	%r10
	cmpq	%r12, %r10
	jb	.Lxz_tail

.Lxz_done:
	/*
	 * Accumulate A^T*y row by row.  For row i, add
	 * A[i,j] * (beta*y[i]) to every x[j].
	 */
	movq	%r12, %rdi
	movq	%r13, %rsi

.Lx_row:
	vmovsd	(%rbx), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vunpcklpd	%xmm2, %xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2

	xorl	%r10d, %r10d
	cmpq	%r11, %r10
	jae	.Lx_tail_check

.Lx_vector:
	vmovupd	(%r14,%r10,8), %ymm4
	vmovupd	(%rsi,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%r10,8)

	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lx_vector

.Lx_tail_check:
	cmpq	%r12, %r10
	jae	.Lx_next_row

.Lx_tail:
	vmovsd	(%r14,%r10,8), %xmm4
	vmovsd	(%rsi,%r10,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%r10,8)

	incq	%r10
	cmpq	%r12, %r10
	jb	.Lx_tail

.Lx_next_row:
	leaq	(%rsi,%r12,8), %rsi
	addq	$8, %rbx
	decq	%rdi
	jne	.Lx_row

	/* Stage 3: w[i] += alpha * dot(A[i,:], x). */
	movq	%r12, %rdi
	movq	%r13, %rsi

.Lw_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d
	cmpq	%r11, %r10
	jae	.Lw_reduce

.Lw_vector:
	vmovupd	(%rsi,%r10,8), %ymm4
	vmovupd	(%r14,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lw_vector

.Lw_reduce:
	/* Reduce the four vector accumulators to xmm0[0]. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%r12, %r10
	jae	.Lw_finish

.Lw_tail:
	vmovsd	(%rsi,%r10,8), %xmm1
	vmovsd	(%r14,%r10,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r10
	cmpq	%r12, %r10
	jb	.Lw_tail

.Lw_finish:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%r15), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)

	leaq	(%rsi,%r12,8), %rsi
	addq	$8, %r15
	decq	%rdi
	jne	.Lw_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
