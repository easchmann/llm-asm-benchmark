	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	# r9 = current row of C, r8 = row i of A, rdx = i.
	movq	%rdx, %r9
	movq	%rcx, %r8
	xorl	%edx, %edx

	# rbx = largest multiple of 4 not exceeding m.
	movq	%rsi, %rbx
	andq	$-4, %rbx

.Louter_test:
	cmpq	%rdi, %rdx
	jge	.Ldone

	# For each row, row j of A starts at row zero and j starts at zero.
	movq	%rcx, %r10
	xorl	%r11d, %r11d

.Linner_test:
	cmpq	%rdx, %r11
	jg	.Lnext_row

	# Compute the dot product of rows i and j of A in ymm2/xmm2.
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax

.Lvector_test:
	cmpq	%rbx, %rax
	jge	.Lreduce

	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four vector lanes to the low scalar lane of xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lscalar_test:
	cmpq	%rsi, %rax
	jge	.Ldot_done

	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lscalar_test

.Ldot_done:
	# C[i][j] = beta * C[i][j] + alpha * dot.
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	# Advance to the next row j of A and the next lower-triangle entry.
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	jmp	.Linner_test

.Lnext_row:
	leaq	(%r9,%rdi,8), %r9
	leaq	(%r8,%rsi,8), %r8
	incq	%rdx
	jmp	.Louter_test

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
