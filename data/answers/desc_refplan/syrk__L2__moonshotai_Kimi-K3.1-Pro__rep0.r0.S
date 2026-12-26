	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	# r9 = current row of C, r8 = current row i of A.
	movq	%rdx, %r9
	movq	%rcx, %r8

	# rbx = number of columns handled by the four-wide vector loop.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# rdx = i.
	xorl	%edx, %edx

.Lrow_test:
	cmpq	%rdi, %rdx
	jge	.Ldone

	# Start with row zero of A and column zero of C for this row.
	movq	%rcx, %r10
	xorl	%r11d, %r11d		# r11 = j

.Lcolumn_loop:
	# Accumulate the dot product of A rows i and j.
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax		# rax = k

.Lvector_test:
	cmpq	%rbx, %rax
	jae	.Lreduce

	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four vector lanes to the low scalar of xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lscalar_test:
	cmpq	%rsi, %rax
	jae	.Lupdate

	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lscalar_test

.Lupdate:
	# C[i][j] = beta * C[i][j] + alpha * dot_product.
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	incq	%r11
	leaq	(%r10,%rsi,8), %r10	# Advance to the next row j of A.
	cmpq	%rdx, %r11
	jle	.Lcolumn_loop

	incq	%rdx
	leaq	(%r8,%rsi,8), %r8	# Next row i of A.
	leaq	(%r9,%rdi,8), %r9	# Next row of C.
	jmp	.Lrow_test

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
