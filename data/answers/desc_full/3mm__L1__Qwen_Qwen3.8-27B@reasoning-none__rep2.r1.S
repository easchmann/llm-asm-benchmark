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

	# Args:
	# %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm, %r9=E
	# 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

	movq	8(%rbp),  %rax     # A
	movq	16(%rbp), %rbx     # B
	movq	24(%rbp), %r12     # F
	movq	32(%rbp), %r13     # C
	movq	40(%rbp), %r14     # D
	movq	48(%rbp), %r15     # G

	# Phase 1: E = A*B
	# A: ni x nk, B: nk x nj, E: ni x nj
	# %rax=A, %rbx=B, %r9=E
	# ni=%rdi, nk=%rdx, nj=%rsi

	movq	$0, %r10            # i
.Lp1_i:
	cmpq	%rdi, %r10
	jge	.Lp1_done
	movq	$0, %r11            # j
.Lp1_j:
	cmpq	%rsi, %r11
	jge	.Lp1_j_done
	movq	$0, %r13            # k
	movsd	(%r9, %r13, 8), %xmm0  # initialize E[i][j] to 0? No, let's just compute sum
	# Actually, let's use a temporary for sum. We'll use %xmm0 for accumulation.
	# But we need to initialize it to 0.
	movsd	$0.0, %xmm0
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
	# %r13=C, %r14=D, %r12=F
	# nj=%rsi, nm=%r8, nl=%rcx

	movq	$0, %r10
.Lp2_i:
	cmpq	%rsi, %r10
	jge	.Lp2_done
	movq	$0, %r11
.Lp2_j:
	cmpq	%rcx, %r11
	jge	.Lp2_j_done
	movsd	$0.0, %xmm0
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
	# %r9=E, %r12=F, %r15=G
	# ni=%rdi, nj=%rsi, nl=%rcx

	movq	$0, %r10
.Lp3_i:
	cmpq	%rdi, %r10
	jge	.Lp3_done
	movq	$0, %r11
.Lp3_j:
	cmpq	%rcx, %r11
	jge	.Lp3_j_done
	movsd	$0.0, %xmm0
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
