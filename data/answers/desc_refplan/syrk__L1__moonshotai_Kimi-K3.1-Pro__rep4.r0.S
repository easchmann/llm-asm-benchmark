	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	# rbx = m rounded down to a multiple of four.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	movq	%rdx, %r9		# r9 = current row of C
	xorl	%edx, %edx		# rdx = i = 0
	movq	%rcx, %r8		# r8 = row i of A

.Lrow_loop:
	cmpq	%rdi, %rdx
	jge	.Ldone

	movq	%rcx, %r10		# r10 = row j of A, initially row 0
	xorl	%r11d, %r11d		# r11 = j = 0

.Lcolumn_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# four-lane dot-product accumulator
	xorl	%eax, %eax		# rax = k = 0

.Lvector_loop:
	cmpq	%rbx, %rax
	jge	.Lreduce

	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	# Reduce ymm2 to a scalar in the low element of xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lscalar_tail:
	cmpq	%rsi, %rax
	jge	.Lstore

	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%rax
	jmp	.Lscalar_tail

.Lstore:
	# C[i][j] = beta * C[i][j] + alpha * dot_product.
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	# advance to row j+1 of A
	incq	%r11
	cmpq	%rdx, %r11
	jle	.Lcolumn_loop		# continue while j <= i

	leaq	(%r9,%rdi,8), %r9	# advance to row i+1 of C
	leaq	(%r8,%rsi,8), %r8	# advance to row i+1 of A
	incq	%rdx
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
