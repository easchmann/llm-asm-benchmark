	.section .text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# System V AMD64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# [rsp+8]  = A
# [rsp+16] = B
# [rsp+24] = F
# [rsp+32] = C
# [rsp+40] = D
# [rsp+48] = G

mm3:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %r8
	pushq %r9

	# Save all arguments to stack for safe access
	# We'll use rbp-relative addressing
	# After pushing all callee-saved regs, rsp is at rbp - 7*8 = rbp - 56
	# Let's allocate local space for arguments
	subq $16, %rsp
	andq $-16, %rsp

	# Save arguments
	movq %rdi, -8(%rbp)     # ni
	movq %rsi, -16(%rbp)    # nj
	movq %rdx, -24(%rbp)    # nk
	movq %rcx, -32(%rbp)    # nl
	movq 56(%rbp), -40(%rbp)    # nm (from r8 saved)
	movq 64(%rbp), -48(%rbp)    # E (from r9 saved)
	movq 72(%rbp), -56(%rbp)    # A
	movq 80(%rbp), -64(%rbp)    # B
	movq 88(%rbp), -72(%rbp)    # F
	movq 96(%rbp), -80(%rbp)    # C
	movq 104(%rbp), -88(%rbp)   # D
	movq 112(%rbp), -96(%rbp)   # G

	# ============================================================
	# Step 1: E = A * B
	# ni x nj = (ni x nk) * (nk x nj)
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# ============================================================

	movq -8(%rbp), %rax     # ni
	movq -16(%rbp), %rcx    # nj
	movq -24(%rbp), %rdx    # nk
	movq -48(%rbp), %rsi    # E
	movq -56(%rbp), %rdi    # A
	movq -64(%rbp), %r8     # B

	movq $0, %r10
.Ls1_i:
	cmpq %rax, %r10
	jge .Ls1_done

	# i = r10
	# A_row = A + i * nk
	# E_row = E + i * nj
	movq %r10, %r11
	imulq %rdx, %r11
	lea 8(%rdi, %r11, 8), %r11  # r11 = A + i*nk*8

	movq %r10, %r12
	imulq %rcx, %r12
	lea 8(%rsi, %r12, 8), %r12  # r12 = E + i*nj*8

	movq $0, %r13           # j = 0
.Ls1_j:
	cmpq %rcx, %r13
	jge .Ls1_next_i

	pxor %xmm0, %xmm0       # sum = 0

	movq $0, %rbx           # k = 0
.Ls1_k:
	cmpq %rdx, %rbx
	jge .Ls1_k_done

	# A[i][k]
	movsd 8(%r11, %rbx, 8), %xmm1

	# B[k][j] = B[k*nj + j]
	movq %rbx, %r14
	imulq %rcx, %r14
	addq %r13, %r14
	lea 8(%r8, %r14, 8), %r15
	movsd 8(%r15), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls1_k

.Ls1_k_done:
	# Store to E[i][j]
	movsd 8(%r12, %r13, 8), %xmm0  # dummy, we store
	movsd %xmm0, 8(%r12, %r13, 8)

	incl %r13
	jmp .Ls1_j

.Ls1_next_i:
	incl %r10
	jmp .Ls1_i

.Ls1_done:

	# ============================================================
	# Step 2: F = C * D
	# nj x nl = (nj x nm) * (nm x nl)
	# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# ============================================================

	movq -16(%rbp), %rcx    # nj
	movq -40(%rbp), %rdx    # nm
	movq -32(%rbp), %rax    # nl
	movq -72(%rbp), %rsi    # F
	movq -80(%rbp), %rdi    # C
	movq -88(%rbp), %r8     # D

	movq $0, %r10
.Ls2_i:
	cmpq %rcx, %r10
	jge .Ls2_done

	# i = r10
	movq %r10, %r11
	imulq %rdx, %r11
	lea 8(%rdi, %r11, 8), %r11  # C + i*nm*8

	movq %r10, %r12
	imulq %rax, %r12
	lea 8(%rsi, %r12, 8), %r12  # F + i*nl*8

	movq $0, %r13           # j = 0
.Ls2_j:
	cmpq %rax, %r13
	jge .Ls2_next_i

	pxor %xmm0, %xmm0

	movq $0, %rbx           # k = 0
.Ls2_k:
	cmpq %rdx, %rbx
	jge .Ls2_k_done

	# C[i][k]
	movsd 8(%r11, %rbx, 8), %xmm1

	# D[k][j] = D[k*nl + j]
	movq %rbx, %r14
	imulq %rax, %r14
	addq %r13, %r14
	lea 8(%r8, %r14, 8), %r15
	movsd 8(%r15), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls2_k

.Ls2_k_done:
	movsd %xmm0, 8(%r12, %r13, 8)

	incl %r13
	jmp .Ls2_j

.Ls2_next_i:
	incl %r10
	jmp .Ls2_i

.Ls2_done:

	# ============================================================
	# Step 3: G = E * F
	# ni x nl = (ni x nj) * (nj x nl)
	# G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
	# ============================================================

	movq -8(%rbp), %rax     # ni
	movq -16(%rbp), %rcx    # nj
	movq -32(%rbp), %rdx    # nl
	movq -48(%rbp), %rsi    # E
	movq -72(%rbp), %rdi    # F
	movq -96(%rbp), %r8     # G

	movq $0, %r10
.Ls3_i:
	cmpq %rax, %r10
	jge .Ls3_done

	# i = r10
	movq %r10, %r11
	imulq %rcx, %r11
	lea 8(%rsi, %r11, 8), %r11  # E + i*nj*8

	movq %r10, %r12
	imulq %rdx, %r12
	lea 8(%r8, %r12, 8), %r12   # G + i*nl*8

	movq $0, %r13           # j = 0
.Ls3_j:
	cmpq %rdx, %r13
	jge .Ls3_next_i

	pxor %xmm0, %xmm0

	movq $0, %rbx           # k = 0
.Ls3_k:
	cmpq %rcx, %rbx
	jge .Ls3_k_done

	# E[i][k]
	movsd 8(%r11, %rbx, 8), %xmm1

	# F[k][j] = F[k*nl + j]
	movq %rbx, %r14
	imulq %rdx, %r14
	addq %r13, %r14
	lea 8(%rdi, %r14, 8), %r15
	movsd 8(%r15), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls3_k

.Ls3_k_done:
	movsd %xmm0, 8(%r12, %r13, 8)

	incl %r13
	jmp .Ls3_j

.Ls3_next_i:
	incl %r10
	jmp .Ls3_i

.Ls3_done:

	# Epilogue
	leave
	ret

	.size mm3, .-mm3
