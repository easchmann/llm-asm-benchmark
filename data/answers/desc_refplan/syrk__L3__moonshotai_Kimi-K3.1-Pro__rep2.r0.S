	.text
	.p2align 4
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	# rbx = m rounded down to a multiple of four.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	movq	%rdx, %r9		# r9 = current row of C
	movq	%rcx, %r8		# r8 = current row i of A
	xorl	%edx, %edx		# rdx = i

.Lrow_loop:
	movq	%rcx, %r10		# r10 = row j of A, initially row 0
	xorl	%r11d, %r11d		# r11 = j

.Lcolumn_loop:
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
	# Reduce the four vector lanes to one scalar in xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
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
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	# Advance to A row j+1.
	incq	%r11
	cmpq	%rdx, %r11
	jle	.Lcolumn_loop		# Continue while j <= i.

	leaq	(%r9,%rdi,8), %r9	# Advance to C row i+1.
	leaq	(%r8,%rsi,8), %r8	# Advance to A row i+1.
	incq	%rdx
	cmpq	%rdi, %rdx
	jl	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
