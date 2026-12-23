	.text
	.globl heat3d
	.p2align 4

heat3d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	pushq	%r8
	pushq	%r9

	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %rbx		# B

	testq	%r15, %r15
	jle	.Ldone

	movsd	.Lc0125(%rip), %xmm0
	movsd	.Lcneg2(%rip), %xmm1

.Ltstep:
	movq	%r14, %rax
	imulq	%r14, %rax
	movq	%rax, %r13		# r13 = n*n

	# ===== Half 1: B[idx] = f(A) =====
	movq	$1, %r10
	movq	%r14, %rax
	decq	%rax
.Lh1_i:
	cmpq	%rax, %r10
	jg	.Lh1_idone

	movq	$1, %r9
	movq	%r14, %rax
	decq	%rax
.Lh1_j:
	cmpq	%rax, %r9
	jg	.Lh1_jdone

	movq	$1, %r8
	movq	%r14, %rax
	decq	%rax
.Lh1_k:
	cmpq	%rax, %r8
	jg	.Lh1_kdone

	movq	%r10, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	movq	%rax, %rdi

	movsd	(%r12, %rdi, 8), %xmm2
	movq	%rdi, %rax
	addq	%r13, %rax
	movsd	(%r12, %rax, 8), %xmm3
	subq	%r13, %rax
	movsd	(%r12, %rax, 8), %xmm4
	movq	%rdi, %rax
	addq	%r14, %rax
	movsd	(%r12, %rax, 8), %xmm5
	subq	%r14, %rax
	movsd	(%r12, %rax, 8), %xmm6
	movq	%rdi, %rax
	addq	$1, %rax
	movsd	(%r12, %rax, 8), %xmm7
	subq	$1, %rax
	movsd	(%r12, %rax, 8), %xmm8

	movsd	%xmm2, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm3, %xmm9
	addsd	%xmm4, %xmm9

	movsd	%xmm2, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm5, %xmm10
	addsd	%xmm6, %xmm10

	movsd	%xmm2, %xmm11
	mulsd	%xmm1, %xmm11
	addsd	%xmm7, %xmm11
	addsd	%xmm8, %xmm11

	mulsd	%xmm0, %xmm9
	mulsd	%xmm0, %xmm10
	mulsd	%xmm0, %xmm11
	addsd	%xmm9, %xmm2
	addsd	%xmm10, %xmm2
	addsd	%xmm11, %xmm2

	movsd	%xmm2, (%rbx, %rdi, 8)

	jmp	.Lh1_kdone

.Lh1_kdone:
	incq	%r8
	jmp	.Lh1_k

.Lh1_jdone:
	incq	%r9
	jmp	.Lh1_j

.Lh1_idone:
	incq	%r10
	jmp	.Lh1_i

	# ===== Half 2: A[idx] = f(B) =====
	movq	$1, %r10
	movq	%r14, %rax
	decq	%rax
.Lh2_i:
	cmpq	%rax, %r10
	jg	.Lh2_idone

	movq	$1, %r9
	movq	%r14, %rax
	decq	%rax
.Lh2_j:
	cmpq	%rax, %r9
	jg	.Lh2_jdone

	movq	$1, %r8
	movq	%r14, %rax
	decq	%rax
.Lh2_k:
	cmpq	%rax, %r8
	jg	.Lh2_kdone

	movq	%r10, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	movq	%rax, %rdi

	movsd	(%rbx, %rdi, 8), %xmm2
	movq	%rdi, %rax
	addq	%r13, %rax
	movsd	(%rbx, %rax, 8), %xmm3
	subq	%r13, %rax
	movsd	(%rbx, %rax, 8), %xmm4
	movq	%rdi, %rax
	addq	%r14, %rax
	movsd	(%rbx, %rax, 8), %xmm5
	subq	%r14, %rax
	movsd	(%rbx, %rax, 8), %xmm6
	movq	%rdi, %rax
	addq	$1, %rax
	movsd	(%rbx, %rax, 8), %xmm7
	subq	$1, %rax
	movsd	(%rbx, %rax, 8), %xmm8

	movsd	%xmm2, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm3, %xmm9
	addsd	%xmm4, %xmm9

	movsd	%xmm2, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm5, %xmm10
	addsd	%xmm6, %xmm10

	movsd	%xmm2, %xmm11
	mulsd	%xmm1, %xmm11
	addsd	%xmm7, %xmm11
	addsd	%xmm8, %xmm11

	mulsd	%xmm0, %xmm9
	mulsd	%xmm0, %xmm10
	mulsd	%xmm0, %xmm11
	addsd	%xmm9, %xmm2
	addsd	%xmm10, %xmm2
	addsd	%xmm11, %xmm2

	movsd	%xmm2, (%r12, %rdi, 8)

	jmp	.Lh2_kdone

.Lh2_kdone:
	incq	%r8
	jmp	.Lh2_k

.Lh2_jdone:
	incq	%r9
	jmp	.Lh2_j

.Lh2_idone:
	incq	%r10
	jmp	.Lh2_i

	decq	%r15
	jg	.Ltstep

.Ldone:
	addq	$48, %rsp
	popq	%r9
	popq	%r8
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	pushq	%r13
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
	.p2align 3
.Lc0125:
	.quad	4593671620372905920
.Lcneg2:
	.quad	13835058055282163712
