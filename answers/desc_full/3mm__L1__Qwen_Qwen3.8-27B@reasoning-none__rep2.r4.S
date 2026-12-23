	.text
	.globl mm3
	.p2align 4
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax

	# System V x86-64 calling convention:
	# %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm, %r9=E
	# A, B, F, C, D, G are in memory after the 7th argument
	# Stack layout after push:
	# [rbp+0] = saved rbp
	# [rbp+8] = return address
	# [rbp-8] = saved r15
	# [rbp-16] = saved r14
	# [rbp-24] = saved r13
	# [rbp-32] = saved r12
	# [rbp-40] = saved rbx
	# [rbp-48] = saved rax
	# Arguments beyond 6th are on stack:
	# [rbp-56] = A (8th arg)
	# [rbp-64] = B (9th arg)
	# [rbp-72] = F (10th arg)
	# [rbp-80] = C (11th arg)
	# [rbp-88] = D (12th arg)
	# [rbp-96] = G (13th arg)

	movq	-56(%rbp), %rax     # A
	movq	-64(%rbp), %rbx     # B
	movq	-72(%rbp), %r12     # F
	movq	-80(%rbp), %r13     # C
	movq	-88(%rbp), %r14     # D
	movq	-96(%rbp), %r15     # G

	# ni=%rdi, nj=%rsi, nk=%rdx, nl=%rcx, nm=%r8, E=%r9

	# Phase 1: E = A*B
	# A: ni x nk, B: nk x nj, E: ni x nj
	# A is %rax, B is %rbx, E is %r9
	# ni=%rdi, nk=%rdx, nj=%rsi

	movq	$0, %r10            # i
.Lp1_i:
	cmpq	%rdi, %r10
	jge	.Lp1_done
	movq	$0, %r11            # j
.Lp1_j:
	cmpq	%rsi, %r11
	jge	.Lp1_j_done
	pxor	%xmm0, %xmm0
	movq	$0, %r13            # k
.Lp1_k:
	cmpq	%rdx, %r13
	jge	.Lp1_k_done
	# idx_a = i*nk + k
	movq	%r10, %r12
	imulq	%rdx, %r12
	addq	%r13, %r12
	movsd	(%rax, %r12, 8), %xmm1
	# idx_b = k*nj + j
	movq	%r13, %r12
	imulq	%rsi, %r12
	addq	%r11, %r12
	movsd	(%rbx, %r12, 8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r13
	jmp	.Lp1_k
.Lp1_k_done:
	# Store E[i][j]
	movq	%r10, %r12
	imulq	%rsi, %r12
	addq	%r11, %r12
	movsd	%xmm0, (%r9, %r12, 8)
	addq	$1, %r11
	jmp	.Lp1_j
.Lp1_j_done:
	addq	$1, %r10
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: F = C*D
	# C: nj x nm, D: nm x nl, F: nj x nl
	# C is %r13, D is %r14, F is %r12
	# nj=%rsi, nm=%r8, nl=%rcx

	movq	$0, %r10
.Lp2_i:
	cmpq	%rsi, %r10
	jge	.Lp2_done
	movq	$0, %r11
.Lp2_j:
	cmpq	%rcx, %r11
	jge	.Lp2_j_done
	pxor	%xmm0, %xmm0
	movq	$0, %r13            # k
.Lp2_k:
	cmpq	%r8, %r13
	jge	.Lp2_k_done
	# C[i][k]: idx = i*nm + k
	movq	%r10, %rax
	imulq	%r8, %rax
	addq	%r13, %rax
	movsd	(%r13, %rax, 8), %xmm1
	# D[k][j]: idx = k*nl + j
	movq	%r13, %rax
	imulq	%rcx, %rax
	addq	%r11, %rax
	movsd	(%r14, %rax, 8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r13
	jmp	.Lp2_k
.Lp2_k_done:
	# F[i][j] = sum
	movq	%r10, %rax
	imulq	%rcx, %rax
	addq	%r11, %rax
	movsd	%xmm0, (%r12, %rax, 8)
	addq	$1, %r11
	jmp	.Lp2_j
.Lp2_j_done:
	addq	$1, %r10
	jmp	.Lp2_i
.Lp2_done:

	# Phase 3: G = E*F
	# E: ni x nj, F: nj x nl, G: ni x nl
	# E is %r9, F is %r12, G is %r15
	# ni=%rdi, nj=%rsi, nl=%rcx

	movq	$0, %r10
.Lp3_i:
	cmpq	%rdi, %r10
	jge	.Lp3_done
	movq	$0, %r11
.Lp3_j:
	cmpq	%rcx, %r11
	jge	.Lp3_j_done
	pxor	%xmm0, %xmm0
	movq	$0, %r13
.Lp3_k:
	cmpq	%rsi, %r13
	jge	.Lp3_k_done
	# E[i][k]: idx = i*nj + k
	movq	%r10, %rax
	imulq	%rsi, %rax
	addq	%r13, %rax
	movsd	(%r9, %rax, 8), %xmm1
	# F[k][j]: idx = k*nl + j
	movq	%r13, %rax
	imulq	%rcx, %rax
	addq	%r11, %rax
	movsd	(%r12, %rax, 8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r13
	jmp	.Lp3_k
.Lp3_k_done:
	movq	%r10, %rax
	imulq	%rcx, %rax
	addq	%r11, %rax
	movsd	%xmm0, (%r15, %rax, 8)
	addq	$1, %r11
	jmp	.Lp3_j
.Lp3_j_done:
	addq	$1, %r10
	jmp	.Lp3_i
.Lp3_done:

	leave
	ret

	.file	1 "mm3.S"
	.section	.note.GNU-stack,"",@progbits
