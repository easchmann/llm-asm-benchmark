	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	movq	%rsi, %r8              # R8 = current matrix row
	leaq	0(,%rdi,8), %rax       # RAX = row stride in bytes
	xorl	%r9d, %r9d             # R9 = i = 0

.Lrow:
	leaq	1(%r9), %r10           # R10 = k = i + 1
	movq	%r10, %rsi
	andq	$-4, %rsi              # RSI = m = k rounded down to multiple of 4

	vxorpd	%ymm0, %ymm0, %ymm0    # vector accumulator
	xorl	%r11d, %r11d           # R11 = j = 0

	cmpq	%rsi, %r11
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r8,%r11,8), %ymm1
	vmovupd	(%rdx,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	cmpq	%rsi, %r11
	jb	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%r10, %r11
	jae	.Lstore
	vmovsd	(%r8,%r11,8), %xmm1
	vmulsd	(%rdx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx,%r9,8)
	incq	%r9
	addq	%rax, %r8
	cmpq	%rdi, %r9
	jne	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
