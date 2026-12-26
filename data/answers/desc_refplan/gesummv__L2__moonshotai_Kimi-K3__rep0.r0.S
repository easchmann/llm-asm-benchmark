	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	/* rdi = n, xmm0 = alpha, xmm1 = beta
	   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4: vector loop bound */
	xorl	%r10d, %r10d		/* i = 0 */
	testq	%rdi, %rdi
	jle	.Ldone
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	/* accumulator for row of A */
	vxorpd	%ymm3, %ymm3, %ymm3	/* accumulator for row of B */
	xorl	%r11d, %r11d		/* j = 0 */
	testq	%rax, %rax
	jle	.Lreduce
.Lvec:
	vmovupd	(%rsi,%r11,8), %ymm4	/* A[i][j..j+3] */
	vmovupd	(%r8,%r11,8), %ymm5	/* x[j..j+3] */
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm4	/* B[i][j..j+3] */
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lvec
.Lreduce:
	/* horizontal sum of ymm2 into xmm2 */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	/* horizontal sum of ymm3 into xmm3 */
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lstore
	vmovsd	(%rsi,%r11,8), %xmm4	/* A[i][j] */
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm4	/* B[i][j] */
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%r11
	jmp	.Lscalar
.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)	/* tmp[i] = A*x row sum */
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * (A*x)[i] */
	vmulsd	%xmm1, %xmm3, %xmm3	/* beta  * (B*x)[i] */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	/* y[i] = alpha*Ax + beta*Bx */
	leaq	(%rsi,%rdi,8), %rsi	/* advance A to next row */
	leaq	(%rdx,%rdi,8), %rdx	/* advance B to next row */
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow
.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
