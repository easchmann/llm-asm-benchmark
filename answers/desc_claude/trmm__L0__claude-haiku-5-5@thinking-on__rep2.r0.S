	.text
	.globl trmm
	.type trmm, @function
trmm:
	# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
	testq	%rdi, %rdi
	jle	.Lret_plain

	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8			# r8  = m
	movq	%rsi, %r9			# r9  = n
	movq	%rdx, %r10			# r10 = A
	movq	%rcx, %r11			# r11 = B
	vbroadcastsd	%xmm0, %ymm3		# ymm3 = alpha in all lanes
	xorl	%r12d, %r12d			# i = 0

.Li_loop:
	cmpq	%r8, %r12
	jge	.Ldone

	# r14 = &B[i][0]
	movq	%r12, %rax
	imulq	%r9, %rax
	leaq	(%r11,%rax,8), %r14

	leaq	1(%r12), %r13			# k = i + 1
.Lk_loop:
	cmpq	%r8, %r13
	jge	.Lk_done

	# ymm1 = broadcast A[k*m + i]
	movq	%r13, %rax
	imulq	%r8, %rax
	addq	%r12, %rax
	vbroadcastsd	(%r10,%rax,8), %ymm1

	# r15 = &B[k][0]
	movq	%r13, %rax
	imulq	%r9, %rax
	leaq	(%r11,%rax,8), %r15

	# B[i][j] += A[k][i] * B[k][j], vectorized over j
	xorl	%ebp, %ebp			# j = 0
.Lj_vec:
	leaq	4(%rbp), %rax
	cmpq	%r9, %rax
	jg	.Lj_tail
	vmovupd	(%r15,%rbp,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r14,%rbp,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rbp,8)
	addq	$4, %rbp
	jmp	.Lj_vec
.Lj_tail:
	cmpq	%r9, %rbp
	jge	.Lk_next
	vmovsd	(%r15,%rbp,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r14,%rbp,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rbp,8)
	incq	%rbp
	jmp	.Lj_tail

.Lk_next:
	incq	%r13
	jmp	.Lk_loop

.Lk_done:
	# B[i][j] = alpha * B[i][j]
	xorl	%ebp, %ebp
.Ls_vec:
	leaq	4(%rbp), %rax
	cmpq	%r9, %rax
	jg	.Ls_tail
	vmovupd	(%r14,%rbp,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rbp,8)
	addq	$4, %rbp
	jmp	.Ls_vec
.Ls_tail:
	cmpq	%r9, %rbp
	jge	.Li_next
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rbp,8)
	incq	%rbp
	jmp	.Ls_tail

.Li_next:
	incq	%r12
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
.Lret_plain:
	ret
	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
