	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	# rbx = m rounded down to a multiple of four.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# r9 = current row of C, r8 = row i of A, rdx = i.
	movq	%rdx, %r9
	movq	%rcx, %r8
	xorl	%edx, %edx

.Lrow_loop:
	# For each row, start with j = 0 and A's row 0.
	movq	%rcx, %r10
	xorl	%r11d, %r11d

.Lcolumn_loop:
	# ymm2 accumulates four independent partial dot-product sums.
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax
	testq	%rbx, %rbx
	je	.Lreduce

.Lvector_dot:
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%rbx, %rax
	jl	.Lvector_dot

.Lreduce:
	# Reduce the four lanes to one scalar in xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	# Handle k = (m & -4) .. m-1.
	cmpq	%rsi, %rax
	jge	.Lstore

.Lscalar_dot:
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lscalar_dot

.Lstore:
	# C[i][j] = beta * C[i][j] + alpha * dot(A[i], A[j]).
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	# Advance to the next j; continue while j <= i.
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	cmpq	%rdx, %r11
	jle	.Lcolumn_loop

	# Advance C and A by one row, then increment i.
	leaq	(%r9,%rdi,8), %r9
	leaq	(%r8,%rsi,8), %r8
	incq	%rdx
	cmpq	%rdi, %rdx
	jl	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
