	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	/* rax = n rounded down to a multiple of four. */
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d		/* i = 0 */

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	/* A row sum */
	vxorpd	%ymm3, %ymm3, %ymm3	/* B row sum */
	xorl	%r11d, %r11d		/* j = 0 */

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovups	(%r8,%r11,8), %ymm4
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	/* Reduce ymm2 to one scalar in xmm2. */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	/* Reduce ymm3 to one scalar in xmm3. */
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lfinish_row

	vmovsd	(%r8,%r11,8), %xmm4
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%r11
	jmp	.Lscalar_loop

.Lfinish_row:
	vmovsd	%xmm2, (%rcx,%r10,8)

	vmulsd	%xmm0, %xmm2, %xmm4	/* alpha * A-sum */
	vmulsd	%xmm1, %xmm3, %xmm5	/* beta * B-sum */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	leaq	0(,%rdi,8), %r11
	addq	%r11, %rsi
	addq	%r11, %rdx

	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
