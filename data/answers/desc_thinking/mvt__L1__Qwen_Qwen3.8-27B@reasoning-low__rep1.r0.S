	.text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	pushq	%r10
	pushq	%r11
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	movq	%r12, %rbp
	andq	$~3, %rbp		# rbp = n & ~3
	# r9 = A

	# ===== PASS 1: x1[i] += dot(A[i,:], y_1) =====
	movq	$0, %r10		# i = 0
.Lp1_outer:
	cmpq	%r10, %r12
	jge	.Lp1_done
	movq	%r10, %rax
	imulq	%r12, %rax
	leaq	(%r9, %rax, 8), %rax	# rax = &A[i*n]
	vpxorq	%ymm0, %ymm0, %ymm0
	movq	$0, %r11
.Lp1_inner:
	cmpq	%rbp, %r11
	jge	.Lp1_tail1
	vmovupd	(%r15, %r11, 8), %ymm1
	vmulpd	(%rax, %r11, 8), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lp1_inner
.Lp1_tail1:
	cmpq	%r12, %r11
	jge	.Lp1_hsum
.Lp1_tail:
	movsd	(%r15, %r11, 8), %xmm1
	mulsd	(%rax, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r11
	cmpq	%r12, %r11
	jl	.Lp1_tail
.Lp1_hsum:
	vperm2f128	%ymm0, %ymm0, $0x01, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vshufpd	%ymm1, %ymm1, $0x01, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vaddsd	(%r13, %r10, 8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %r10, 8)
	addq	$1, %r10
	jmp	.Lp1_outer
.Lp1_done:

	# ===== PASS 2: x2[i] += sum_j A[j*n+i] * y_2[j] =====
	movq	$0, %r10		# i = 0 (column group start)
.Lp2_outer:
	cmpq	%rbp, %r10
	jge	.Lp2_tail_outer
	vpxorq	%ymm0, %ymm0, %ymm0
	movq	%r10, %rax
	leaq	(%r9, %rax, 8), %rax	# rax = &A[0*n + i]
	movq	%r12, %rcx
	shlq	$3, %rcx			# rcx = n*8 (row stride in bytes)
	movq	$0, %r11
.Lp2_inner:
	cmpq	%r11, %r12
	jge	.Lp2_store
	vbroadcastsd	(%rbx, %r11, 8), %ymm1
	vmulpd	(%rax), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rcx, %rax
	addq	$1, %r11
	jmp	.Lp2_inner
.Lp2_store:
	vaddpd	(%r14, %r10, 8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14, %r10, 8)
	addq	$4, %r10
	jmp	.Lp2_outer
.Lp2_tail_outer:
	cmpq	%r10, %r12
	jge	.Ldone
.Lp2_tail:
	movsd	(%r14, %r10, 8), %xmm0
	movq	$0, %r11
.Lp2_tail_inner:
	cmpq	%r11, %r12
	jge	.Lp2_tail_store
	movq	%r11, %rax
	imulq	%r12, %rax		# rax = j*n
	addq	%r10, %rax		# rax = j*n + i
	movsd	(%r9, %rax, 8), %xmm1
	mulsd	(%rbx, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r11
	jmp	.Lp2_tail_inner
.Lp2_tail_store:
	movsd	%xmm0, (%r14, %r10, 8)
	addq	$1, %r10
	cmpq	%r10, %r12
	jl	.Lp2_tail
.Ldone:
	popq	%r11
	popq	%r10
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size mvt, .-mvt
