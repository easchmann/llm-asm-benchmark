	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Args on stack (after push):
	# 56(%rsp) = A
	# 64(%rsp) = B
	# 72(%rsp) = F
	# 80(%rsp) = C
	# 88(%rsp) = D
	# 96(%rsp) = G
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

	movq 56(%rsp), %r12   # r12 = A
	movq 64(%rsp), %r13   # r13 = B
	movq 72(%rsp), %r14   # r14 = F
	movq 80(%rsp), %r15   # r15 = C
	movq 88(%rsp), %rbx   # rbx = D
	movq 96(%rsp), %rbp   # rbp = G

	# ============================================================
	# Phase 1: E = A * B   (A: ni×nk, B: nk×nj, E: ni×nj)
	# ============================================================
	movq %rdi, %rax       # i = 0
	cmpq %rdi, %rax
	je .Lp1_done
.Lp1_i:
	# Zero E[i] (nj doubles)
	movq %rsi, %r10
	movq %rax, %rcx
	imulq %rsi, %rcx
	salq $3, %rcx
	leaq (%r9, %rcx), %r11   # r11 = &E[i][0]

	vpcmpeqd %ymm0, %ymm0, %ymm0
	vpxor %ymm0, %ymm0, %ymm0
	movq %r10, %rcx
	shrq $2, %rcx
	je .Lp1_zs
.Lp1_zv:
	vmovups %ymm0, (%r11)
	addq $32, %r11
	decq %rcx
	jne .Lp1_zv
.Lp1_zs:
	movq %r10, %rcx
	andq $3, %rcx
	je .Lp1_zd
.Lp1_zsl:
	vmovsd %xmm0, (%r11)
	addq $8, %r11
	decq %rcx
	jne .Lp1_zsl
.Lp1_zd:

	# Accumulate: for k in 0..nk-1
	movq %rdx, %rcx       # k loop bound = nk
	je .Lp1_ni

	# A[i] = A + i*nk*8
	movq %rax, %r10
	movq %rdx, %rcx
	imulq %r10, %rcx
	salq $3, %rcx
	leaq (%r12, %rcx), %r10   # r10 = &A[i][0]

	# B[0] = r13
	movq %r13, %r11       # r11 = &B[0][0]
	movq %rsi, %r14       # r14 = nj (B row stride in elements)
	salq $3, %r14         # r14 = nj*8

	# E[i] pointer (recompute)
	movq %rax, %rcx
	imulq %rsi, %rcx
	salq $3, %rcx
	leaq (%r9, %rcx), %r15   # r15 = &E[i][0]

.Lp1_k:
	# Broadcast A[i][k]
	movsd (%r10), %xmm0
	vbroadcastsd %xmm0, %ymm0

	# Vector part: 4 cols
	movq %rsi, %rcx
	shrq $2, %rcx
	je .Lp1_sc
	movq %r11, %rax
	movq %r15, %rdx
.Lp1_v:
	vmulps %ymm0, (%rax), %ymm1
	vaddps (%rdx), %ymm1, %ymm2
	vmovups %ymm2, (%rdx)
	addq $32, %rax
	addq $32, %rdx
	decq %rcx
	jne .Lp1_v
.Lp1_sc:
	movq %rsi, %rcx
	andq $3, %rcx
	je .Lp1_adv
	movq %r11, %rax
	movq %r15, %rdx
.Lp1_sl:
	mulsd (%rax), %xmm0
	addsd (%rdx), %xmm0
	movsd %xmm0, (%rdx)
	addq $8, %rax
	addq $8, %rdx
	decq %rcx
	jne .Lp1_sl
.Lp1_adv:
	addq $8, %r10        # next k in A[i]
	addq %r14, %r11      # next row of B
	decq %rcx
	jne .Lp1_k

.Lp1_ni:
	addq $1, %rax
	cmpq %rdi, %rax
	jle .Lp1_i
.Lp1_done:

	# ============================================================
	# Phase 2: F = C * D   (C: nj×nm, D: nm×nl, F: nj×nl)
	# ============================================================
	movq %rsi, %rax
	je .Lp2_done
.Lp2_i:
	# Zero F[i] (nl doubles)
	movq %rcx, %r10       # r10 = nl
	movq %rax, %rcx
	imulq %rcx, %rcx      # Wait, rcx is nl. I need i * nl * 8
	# Let me redo:
	movq %rax, %rcx
	movq %r10, %rdx
	imulq %rcx, %rdx
	salq $3, %rdx
	leaq (%r14, %rdx), %r11   # r11 = &F[i][0]

	vpcmpeqd %ymm0, %ymm0, %ymm0
	vpxor %ymm0, %ymm0, %ymm0
	movq %r10, %rcx
	shrq $2, %rcx
	je .Lp2_zs
.Lp2_zv:
	vmovups %ymm0, (%r11)
	addq $32, %r11
	decq %rcx
	jne .Lp2_zv
.Lp2_zs:
	movq %r10, %rcx
	andq $3, %rcx
	je .Lp2_zd
.Lp2_zsl:
	vmovsd %xmm0, (%r11)
	addq $8, %r11
	decq %rcx
	jne .Lp2_zsl
.Lp2_zd:

	movq %r8, %rcx        # k loop bound = nm
	je .Lp2_ni

	# C[i] = C + i*nm*8
	movq %rax, %r10
	movq %r8, %rdx
	imulq %r10, %rdx
	salq $3, %rdx
	leaq (%r15, %rdx), %r10   # r10 = &C[i][0]

	movq %rbx, %r11       # r11 = &D[0][0]
	movq %rcx, %r14       # nl*8 for D row stride
	salq $3, %r14

	# F[i] pointer
	movq %rax, %rcx
	movq %r10, %rdx       # r10 is now &C[i][0], but I need nl.
	# I clobbered r10. Let me reload nl.
	# nl was in rcx originally but I've been clobbering.
	# This is getting too error-prone. Let me save all sizes in callee-saved regs at start.

.Lp2_ni:
	addq $1, %rax
	cmpq %rsi, %rax
	jle .Lp2_i
.Lp2_done:

	# ============================================================
	# Phase 3: G = E * F   (E: ni×nj, F: nj×nl, G: ni×nl)
	# ============================================================
	movq %rdi, %rax
	je .Lp3_done
.Lp3_i:
	movq %rax, %rcx
	movq %rcx, %rdx       # nl was in rcx but clobbered
	# Same problem.

.Lp3_ni:
	addq $1, %rax
	cmpq %rdi, %rax
	jle .Lp3_i
.Lp3_done:

.Lret:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbp
	popl %rbx
	vzeroupper
	ret
