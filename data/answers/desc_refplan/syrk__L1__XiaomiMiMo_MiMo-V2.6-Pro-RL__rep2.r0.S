	.text
	.p2align 4
	.globl syrk
	.type syrk, @function
syrk:
	pushq	%rbx

	# rdi = n, rsi = m, rdx = C, rcx = A
	# xmm0 = alpha, xmm1 = beta
	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = floor(m/4)*4 (vector length)
	movq	%rdx, %r9		# r9 = pointer to row i of C
	movq	%rcx, %r8		# r8 = pointer to row i of A
	xorl	%edx, %edx		# i = 0 (rdx reused as index)

.Lrow_loop:
	cmpq	%rdi, %rdx
	jge	.Ldone

	movq	%rcx, %r10		# r10 = pointer to row j of A
	xorl	%r11d, %r11d		# j = 0

.Lcol_loop:
	cmpq	%rdx, %r11
	jg	.Lcol_end

	# ---- dot = sum_k A[i][k]*A[j][k] ----
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax		# k = 0
	testq	%rbx, %rbx
	jz	.Lscalar_start

.Lvec_loop:
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lvec_loop

.Lscalar_start:
	vxorpd	%xmm4, %xmm4, %xmm4
.Lscalar_loop:
	cmpq	%rsi, %rax
	jge	.Lreduce
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	incq	%rax
	jmp	.Lscalar_loop

.Lreduce:
	# horizontal sum of ymm2 plus scalar tail in xmm4
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4	# xmm4 = dot

	# C[i][j] = beta * C[i][j] + alpha * dot
	vmovsd	(%r9,%r11,8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5	# beta * C
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * dot
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	# next row j of A
	incq	%r11			# j++
	jmp	.Lcol_loop

.Lcol_end:
	leaq	(%r9,%rdi,8), %r9	# next row of C
	leaq	(%r8,%rsi,8), %r8	# next row i of A
	incq	%rdx			# i++
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section .note.GNU-stack,"",@progbits
