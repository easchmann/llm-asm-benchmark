	.text
	.globl	gemver
	.type	gemver, @function
	.align	16
gemver:
	/*
	 * System V AMD64 arguments:
	 *   n    = rdi          alpha = xmm0      beta = xmm1
	 *   A    = rsi          u1 = rdx   v1 = rcx   u2 = r8   v2 = r9
	 *   w, x, y, z are on the stack at 8, 16, 24, 32(%rsp) on entry.
	 *
	 * Registers kept for the whole function:
	 *   rdi  = n
	 *   rsi  = A (base)
	 *   r10  = w   r11 = x   rbx = y   r12 = z
	 *   r13  = pointer to the current row of A
	 *   r14  = row index,  rax = column index
	 *   r15  = n & ~3   (elements processed 4 at a time)
	 *   xmm0/xmm1 = alpha / beta
	 */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		/* w   (5 pushes: 8 + 40) */
	movq	56(%rsp), %r11		/* x   */
	movq	64(%rsp), %rbx		/* y   */
	movq	72(%rsp), %r12		/* z   */

	movq	%rdi, %r15
	andq	$-4, %r15		/* r15 = n & ~3 */

	/* ------------------------------------------------------------
	   First loop:  A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
	   ------------------------------------------------------------ */
	movq	%rsi, %r13		/* row pointer */
	xorq	%r14, %r14		/* i = 0 */
.L1_rows:
	cmpq	%rdi, %r14
	jae	.L1_done

	vbroadcastsd (%rdx,%r14,8), %ymm2	/* u1[i] */
	vbroadcastsd (%r8,%r14,8), %ymm3		/* u2[i] */

	xorq	%rax, %rax			/* j = 0 */
	cmpq	%r15, %rax
	jae	.L1_tail
.L1_body:
	vmovupd	(%rcx,%rax,8), %ymm5		/* v1[j..j+3] */
	vmulpd	%ymm2, %ymm5, %ymm5		/* u1[i]*v1[j] */
	vmovupd	(%r13,%rax,8), %ymm4		/* A[i][j..] */
	vaddpd	%ymm5, %ymm4, %ymm4		/* A + u1*v1 */
	vmovupd	(%r9,%rax,8), %ymm6		/* v2[j..] */
	vmulpd	%ymm3, %ymm6, %ymm6		/* u2[i]*v2[j] */
	vaddpd	%ymm6, %ymm4, %ymm4		/* (A + u1*v1) + u2*v2 */
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L1_body
.L1_tail:
	cmpq	%rdi, %rax
	jae	.L1_next
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r13,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L1_tail
.L1_next:
	leaq	(%r13,%rdi,8), %r13	/* next row of A */
	addq	$1, %r14
	jmp	.L1_rows
.L1_done:

	/* ------------------------------------------------------------
	   Second loop:  x[i] += beta*A[j][i]*y[j]   (uses updated A)
	   Run as: for every row r of A:  x[c] += (beta*A[r][c])*y[r]
	   ------------------------------------------------------------ */
	vbroadcastsd %xmm1, %ymm7	/* beta in all four lanes */
	movq	%rsi, %r13
	xorq	%r14, %r14		/* r = 0 */
.L2_rows:
	cmpq	%rdi, %r14
	jae	.L2_done

	vbroadcastsd (%rbx,%r14,8), %ymm2	/* y[r] */

	xorq	%rax, %rax
	cmpq	%r15, %rax
	jae	.L2_tail
.L2_body:
	vmovupd	(%r13,%rax,8), %ymm4		/* A[r][c..] */
	vmulpd	%ymm7, %ymm4, %ymm4		/* beta * A[r][c] */
	vmulpd	%ymm2, %ymm4, %ymm4		/* (beta*A) * y[r] */
	vaddpd	(%r11,%rax,8), %ymm4, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L2_body
.L2_tail:
	cmpq	%rdi, %rax
	jae	.L2_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r11,%rax,8), %xmm4, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L2_tail
.L2_next:
	leaq	(%r13,%rdi,8), %r13
	addq	$1, %r14
	jmp	.L2_rows
.L2_done:

	/* ------------------------------------------------------------
	   Third loop:  x[i] += z[i]
	   ------------------------------------------------------------ */
	xorq	%rax, %rax
	cmpq	%r15, %rax
	jae	.L3_tail
.L3_body:
	vmovupd	(%r11,%rax,8), %ymm4
	vaddpd	(%r12,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L3_body
.L3_tail:
	cmpq	%rdi, %rax
	jae	.L3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vaddsd	(%r12,%rax,8), %xmm4, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L3_tail
.L3_done:

	/* ------------------------------------------------------------
	   Fourth loop:  w[i] += alpha * (A[i] . x)
	   ------------------------------------------------------------ */
	movq	%rsi, %r13
	xorq	%r14, %r14		/* i = 0 */
.L4_rows:
	cmpq	%rdi, %r14
	jae	.L4_done

	vxorpd	%ymm4, %ymm4, %ymm4		/* 4-lane accumulator */
	xorq	%rax, %rax
	cmpq	%r15, %rax
	jae	.L4_reduce
.L4_body:
	vmovupd	(%r13,%rax,8), %ymm5		/* A[i][j..] */
	vmulpd	(%r11,%rax,8), %ymm5, %ymm5	/* A[i][j]*x[j] */
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L4_body
.L4_reduce:
	vextractf128 $1, %ymm4, %xmm5		/* [s2, s3] */
	vaddpd	%xmm5, %xmm4, %xmm5		/* [s0+s2, s1+s3] */
	vhaddpd	%xmm5, %xmm5, %xmm7		/* [d, d] */
	cmpq	%rdi, %rax
	jae	.L4_update
.L4_tail:
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	(%r11,%rax,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L4_tail
.L4_update:
	vmulsd	%xmm0, %xmm7, %xmm7		/* alpha * d */
	vmovsd	(%r10,%r14,8), %xmm5		/* w[i] */
	vaddsd	%xmm7, %xmm5, %xmm5
	vmovsd	%xmm5, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	addq	$1, %r14
	jmp	.L4_rows
.L4_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
