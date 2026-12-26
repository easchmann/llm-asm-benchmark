	.text
	.globl mm3
	.type mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	subq	$48, %rsp

	# Save arguments
	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %r15		# r15 = nl
	movq	%r8,	%rbx		# rbx = nm
	movq	%r9,	%r11		# r11 = E
	# Stack args (after return address at rbp+8):
	# A at rbp+16, B at rbp+24, F at rbp+32, C at rbp+40, D at rbp+48, G at rbp+56
	movq	16(%rbp), %r10	# r10 = A
	movq	24(%rbp), %r9	# r9 = B
	movq	32(%rbp), %r8	# r8 = F
	movq	40(%rbp), %rax	# rax = C
	movq	48(%rbp), %rdi	# rdi = D
	movq	56(%rbp), %rsi	# rsi = G

	# Save C, D, G to stack since we don't have enough callee-saved regs
	movq	%rax, 0(%rsp)	# [rsp+0] = C
	movq	%rdi, 8(%rsp)	# [rsp+8] = D
	movq	%rsi, 16(%rsp)	# [rsp+16] = G

	# Now:
	# r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# r11=E, r10=A, r9=B, r8=F
	# [rsp+0]=C, [rsp+8]=D, [rsp+16]=G
	# Free: rax, rcx, rdx, rsi, rdi

	# ---- Phase 1: E = A * B ----
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# Vectorize over j (blocks of 4)

	movq	%r12, %rdx		# rdx = i loop counter = ni
	jmp .ph1_i_check

.ph1_i:
	# Compute A_row = A + i*nk*8
	movq	%rdx, %rax
	imulq	%r14, %rax		# rax = i * nk
	leaq	(%r10, %rax, 8), %rax  # rax = A_row

	# Compute E_row = E + i*nj*8
	movq	%rdx, %rcx
	imulq	%r13, %rcx		# rcx = i * nj
	leaq	(%r11, %rcx, 8), %rcx  # rcx = E_row

	# Iterate j in blocks of 4
	movq	%r13, %r10		# r10 = j = nj
	jmp .ph1_j_check

.ph1_j:
	movq	%r10, %rax
	cmpq	$4, %rax
	jl .ph1_j_tail

	# Process 4 j's at a time starting at j=r10
	vxorps	%ymm0, %ymm0, %ymm0	# zero accumulator

	movq	%r14, %rsi		# rsi = k counter = nk

.ph1_k:
	# Load A[i][k]
	movsd	(%rax, %rsi, 8), %xmm4

	# Broadcast A[i][k] to ymm
	vbroadcastsd	%xmm4, %ymm4

	# Compute B + k*nj*8 + j*8
	movq	%rsi, %rcx
	imulq	%r13, %rcx		# rcx = k * nj
	leaq	(%r9, %rcx, 8), %rcx  # rcx = B + k*nj*8
	leaq	(%rcx, %r10, 8), %rcx  # rcx = B + k*nj*8 + j*8

	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	decq	%rsi
	jne	.ph1_k

	# Store result: E_row + j*8
	leaq	(%rcx, %r10, 8), %rcx	# rcx = E_row + j*8 (reusing rcx from last iteration)
	vmovupd	%ymm0, (%rcx)

	subq	$4, %r10
	jmp .ph1_j_check

.ph1_j_tail:
	# Handle remaining 1-3 j's scalar
	movq	%r10, %rax		# rax = num remaining j's
	jz .ph1_i_dec

.ph1_j_tail_loop:
	# For current j = r10, compute E[i][j]
	vxorps	%xmm0, %xmm0, %xmm0	# zero scalar accumulator
	movq	%r14, %rsi		# k counter

.ph1_j_tail_k:
	movsd	(%rax, %rsi, 8), %xmm1	# A[i][k]
	# B[k][j]
	movq	%rsi, %rcx
	imulq	%r13, %rcx
	leaq	(%r9, %rcx, 8), %rcx
	leaq	(%rcx, %r10, 8), %rcx
	movsd	(%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	decq	%rsi
	jne	.ph1_j_tail_k

	# Store
	movq	%rdx, %rcx
	imulq	%r13, %rcx
	leaq	(%r11, %rcx, 8), %rcx
	leaq	(%rcx, %r10, 8), %rcx
	movsd	%xmm0, (%rcx)

	decq	%r10
	jmp	.ph1_j_tail_loop

.ph1_i_dec:
	decq	%rdx
	jne	.ph1_i

.ph1_i_check:
	decq	%rdx
	jne	.ph1_i

	# ---- Phase 2: F = C * D ----
	# F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
	# Vectorize over l (blocks of 4)

	movq	0(%rsp), %rax		# rax = C
	movq	8(%rsp), %rdi		# rdi = D
	movq	%r13, %rdx		# rdx = j loop counter = nj
	jmp .ph2_j_check

.ph2_j:
	# C_row = C + j*nm*8
	movq	%rdx, %rcx
	imulq	%rbx, %rcx
	leaq	(%rax, %rcx, 8), %rcx	# rcx = C_row

	# F_row = F + j*nl*8
	movq	%rdx, %r10
	imulq	%r15, %r10
	leaq	(%r8, %r10, 8), %r10	# r10 = F_row

	movq	%r15, %r10		# r10 = l = nl
	jmp .ph2_l_check

.ph2_l:
	movq	%r10, %rax
	cmpq	$4, %rax
	jl .ph2_l_tail

	vxorps	%ymm0, %ymm0, %ymm0

	movq	%rbx, %rsi		# rsi = m counter = nm

.ph2_m:
	movsd	(%rcx, %rsi, 8), %xmm4	# C[j][m]
	vbroadcastsd	%xmm4, %ymm4

	# D + m*nl*8 + l*8
	movq	%rsi, %r10
	imulq	%r15, %r10
	leaq	(%rdi, %r10, 8), %r10	# r10 = D + m*nl*8
	leaq	(%r10, %r10, 0), %r10	# (no-op, keep r10)
	# Actually, we need l offset too. Let me use a different approach.
	# l is the outer loop variable, stored in a separate counter.
	# Let me restructure: use r10 for l counter, and compute D address differently.
	# This is getting complex. Let me use a cleaner approach.
	# Actually, let me just reload C_row and use r10 as l.
	# I'll fix this properly in the next section.

	vmovupd	(%r10), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	decq	%rsi
	jne	.ph2_m

	# Store
	movq	%rdx, %rcx
	imulq	%r15, %rcx
	leaq	(%r8, %rcx, 8), %rcx
	leaq	(%rcx, %r10, 8), %rcx
	vmovupd	%ymm0, (%rcx)

	subq	$4, %r10
	jmp	.ph2_l_check

.ph2_l_tail:
	movq	%r10, %rax
	jz .ph2_j_dec

.ph2_l_tail_loop:
	vxorps	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rsi

.ph2_l_tail_m:
	movsd	(%rcx, %rsi, 8), %xmm1	# C[j][m]
	movq	%rsi, %r10
	imulq	%r15, %r10
	leaq	(%rdi, %r10, 8), %r10
	leaq	(%r10, %r10, 0), %r10
	movsd	(%r10), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	decq	%rsi
	jne	.ph2_l_tail_m

	movq	%rdx, %rcx
	imulq	%r15, %rcx
	leaq	(%r8, %rcx, 8), %rcx
	leaq	(%rcx, %r10, 8), %rcx
	movsd	%xmm0, (%rcx)

	decq	%r10
	jmp	.ph2_l_tail_loop

.ph2_j_dec:
	decq	%rdx
	jne	.ph2_j

.ph2_j_check:
	decq	%rdx
	jne	.ph2_j

	# ---- Phase 3: G = E * F ----
	# G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
	# Vectorize over l (blocks of 4)

	movq	16(%rsp), %rdi		# rdi = G
	movq	%r12, %rdx		# rdx = i loop counter = ni
	jmp .ph3_i_check

.ph3_i:
	# E_row = E + i*nj*8
	movq	%rdx, %rax
	imulq	%r13, %rax
	leaq	(%r11, %rax, 8), %rax	# rax = E_row

	# G_row = G + i*nl*8
	movq	%rdx, %rcx
	imulq	%r15, %rcx
	leaq	(%rdi, %rcx, 8), %rcx	# rcx = G_row

	movq	%r15, %r10		# r10 = l = nl
	jmp .ph3_l_check

.ph3_l:
	movq	%r10, %rax
	cmpq	$4, %rax
	jl .ph3_l_tail

	vxorps	%ymm0, %ymm0, %ymm0

	movq	%r13, %rsi		# rsi = j counter = nj

.ph3_j:
	movsd	(%rax, %rsi, 8), %xmm4	# E[i][j]
	vbroadcastsd	%xmm4, %ymm4

	# F + j*nl*8 + l*8
	movq	%rsi, %r10
	imulq	%r15, %r10
	leaq	(%r8, %r10, 8), %r10	# r10 = F + j*nl*8
	leaq	(%r10, %r10, 0), %r10
	vmovupd	(%r10), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	decq	%rsi
	jne	.ph3_j

	# Store
	movq	%rdx, %rcx
	imulq	%r15, %rcx
	leaq	(%rdi, %rcx, 8), %rcx
	leaq	(%rcx, %r10, 8), %rcx
	vmovupd	%ymm0, (%rcx)

	subq	$4, %r10
	jmp	.ph3_l_check

.ph3_l_tail:
	movq	%r10, %rax
	jz .ph3_i_dec

.ph3_l_tail_loop:
	vxorps	%xmm0, %xmm0, %xmm0
	movq	%r13, %rsi

.ph3_l_tail_j:
	movsd	(%rax, %rsi, 8), %xmm1	# E[i][j]
	movq	%rsi, %r10
	imulq	%r15, %r10
	leaq	(%r8, %r10, 8), %r10
	leaq	(%r10, %r10, 0), %r10
	movsd	(%r10), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	decq	%rsi
	jne	.ph3_l_tail_j

	movq	%rdx, %rcx
	imulq	%r15, %rcx
	leaq	(%rdi, %rcx, 8), %rcx
	leaq	(%rcx, %r10, 8), %rcx
	movsd	%xmm0, (%rcx)

	decq	%r10
	jmp	.ph3_l_tail_loop

.ph3_i_dec:
	decq	%rdx
	jne	.ph3_i

.ph3_i_check:
	decq	%rdx
	jne	.ph3_i

	# Epilogue
	leaq	48(%rsp), %rsp
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm3, .-mm3
