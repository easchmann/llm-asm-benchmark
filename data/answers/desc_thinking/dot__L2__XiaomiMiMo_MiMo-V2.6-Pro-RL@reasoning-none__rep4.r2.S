	.text
	.globl dot
	.type dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	vzeroupper
	vpxor	%xmm0, %xmm0, %xmm0	# accumulator
	movq	$0, %rax

.loop:
	cmpq	%rdi, %rax
	jae	.end
	# simple scalar FMA for simplicity and correctness
	vmovsd	(%rsi,%rax,8), %xmm1
	vfmadd231sd (%rdx,%rax,8), %xmm1, %xmm0
	incq	%rax
	jmp	.loop

.end:
	ret
	.size dot, .-dot
