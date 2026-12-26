	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	# rbx = largest multiple of 4 not exceeding m.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# r8 = A row i, r9 = C row i, rdx = i.
	movq	%rcx, %r8
	movq	%rdx, %r9
	xorl	%edx, %edx

.Lrow_loop:
	# For each row, start again with A row 0 and j = 0.
	movq	%rcx, %r10
	xorl	%r11d, %r11d

.Lcolumn_loop:
	# Accumulate A[i][:] * A[j][:] in four vector lanes.
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax
	cmpq	%rbx, %rax
	jae	.Lreduce

.Ldot_vector:
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Ldot_vector

.Lreduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Ldot_scalar:
	cmpq	%rsi, %rax
	jae	.Ldot_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Ldot_scalar

.Ldot_done:
	# C[i][j] = alpha * dot + beta * C[i][j].
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)

	# Advance to the next A row and the next lower-triangle column.
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	cmpq	%rdx, %r11
	jbe	.Lcolumn_loop

	# Advance both row-i pointers and the row index.
	leaq	(%r8,%rsi,8), %r8
	leaq	(%r9,%rdi,8), %r9
	incq	%rdx
	cmpq	%rdi, %rdx
	jb	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
