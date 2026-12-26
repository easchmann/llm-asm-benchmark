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

	# Save arguments to memory for safe access
	# Allocate space for 10 arguments (8 bytes each = 80 bytes)
	# Align stack to 16 bytes
	subq $112, %rsp
	andq $-16, %rsp

	# Save arguments at fixed offsets from rbp
	# rbp is now at original rbp
	# Let's use rbp-relative with negative offsets for arguments
	# But we've already pushed callee-saved regs, so let's use a different approach.
	
	# Actually, let's just save all arguments to the stack area we just allocated
	# Arguments are at:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, [old_rsp+8]=A, [old_rsp+16]=B, [old_rsp+24]=F, [old_rsp+32]=C, [old_rsp+40]=D, [old_rsp+48]=G
	
	# Save to local variables. Let's use rbp-relative with negative offsets.
	# After push rbp and push of 7 callee-saved regs, rsp = rbp - 8 - 7*8 = rbp - 64
	# But we also did subq $112, %rsp and andq $-16, %rsp
	# This is getting messy. Let me use a cleaner approach.

	# Let me restart with a cleaner stack frame.
	# Actually, let's just use the arguments directly from their original positions.
	# But we need to save them since we'll clobber registers.

	# Let me save them to local variables at fixed offsets from rbp.
	# rbp = saved old rbp
	# The original arguments in registers: rdi, rsi, rdx, rcx, r8, r9
	# The original arguments on stack: [rsp_at_entry+8] through [rsp_at_entry+48]
	# But rsp has changed. Let me use rbp to reference the original stack frame.
	
	# When we enter, rbp was set to current rsp (after push rbp).
	# So rbp points to the saved rbp.
	# The original rsp (before push rbp) = rbp + 8.
	# So original arguments on stack are at rbp+8+8, rbp+8+16, etc.
	
	# Save arguments:
	movq %rdi, -8(%rbp)      # ni
	movq %rsi, -16(%rbp)     # nj
	movq %rdx, -24(%rbp)     # nk
	movq %rcx, -32(%rbp)     # nl
	movq %r8,  -40(%rbp)     # nm
	movq %r9,  -48(%rbp)     # E
	movq 16(%rbp), -56(%rbp) # A
	movq 24(%rbp), -64(%rbp) # B
	movq 32(%rbp), -72(%rbp) # F
	movq 40(%rbp), -80(%rbp) # C
	movq 48(%rbp), -88(%rbp) # D
	movq 56(%rbp), -96(%rbp) # G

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

	movq $0, %r10           # i
.Ls1_i:
	cmpq %rax, %r10
	jge .Ls1_done

	# A_row = A + i * nk * 8
	movq %r10, %r11
	imulq %rdx, %r11
	shlq $3, %r11
	lea (%rdi, %r11), %r11  # r11 = &A[i][0]

	# E_row = E + i * nj * 8
	movq %r10, %r12
	imulq %rcx, %r12
	shlq $3, %r12
	lea (%rsi, %r12), %r12  # r12 = &E[i][0]

	movq $0, %r13           # j
.Ls1_j:
	cmpq %rcx, %r13
	jge .Ls1_next_i

	pxor %xmm0, %xmm0       # sum = 0

	movq $0, %rbx           # k
.Ls1_k:
	cmpq %rdx, %rbx
	jge .Ls1_k_done

	# A[i][k] at r11 + k*8
	movsd (%r11, %rbx, 8), %xmm1

	# B[k][j] = B[k*nj + j]
	movq %rbx, %r14
	imulq %rcx, %r14
	addq %r13, %r14
	shlq $3, %r14
	lea (%r8, %r14), %r15
	movsd (%r15), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls1_k

.Ls1_k_done:
	# Store to E[i][j] at r12 + j*8
	movsd %xmm0, (%r12, %r13, 8)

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

	movq $0, %r10           # i
.Ls2_i:
	cmpq %rcx, %r10
	jge .Ls2_done

	# C_row = C + i * nm * 8
	movq %r10, %r11
	imulq %rdx, %r11
	shlq $3, %r11
	lea (%rdi, %r11), %r11  # r11 = &C[i][0]

	# F_row = F + i * nl * 8
	movq %r10, %r12
	imulq %rax, %r12
	shlq $3, %r12
	lea (%rsi, %r12), %r12  # r12 = &F[i][0]

	movq $0, %r13           # j
.Ls2_j:
	cmpq %rax, %r13
	jge .Ls2_next_i

	pxor %xmm0, %xmm0

	movq $0, %rbx           # k
.Ls2_k:
	cmpq %rdx, %rbx
	jge .Ls2_k_done

	# C[i][k]
	movsd (%r11, %rbx, 8), %xmm1

	# D[k][j] = D[k*nl + j]
	movq %rbx, %r14
	imulq %rax, %r14
	addq %r13, %r14
	shlq $3, %r14
	lea (%r8, %r14), %r15
	movsd (%r15), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls2_k

.Ls2_k_done:
	movsd %xmm0, (%r12, %r13, 8)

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

	movq $0, %r10           # i
.Ls3_i:
	cmpq %rax, %r10
	jge .Ls3_done

	# E_row = E + i * nj * 8
	movq %r10, %r11
	imulq %rcx, %r11
	shlq $3, %r11
	lea (%rsi, %r11), %r11  # r11 = &E[i][0]

	# G_row = G + i * nl * 8
	movq %r10, %r12
	imulq %rdx, %r12
	shlq $3, %r12
	lea (%r8, %r12), %r12   # r12 = &G[i][0]

	movq $0, %r13           # j
.Ls3_j:
	cmpq %rdx, %r13
	jge .Ls3_next_i

	pxor %xmm0, %xmm0

	movq $0, %rbx           # k
.Ls3_k:
	cmpq %rcx, %rbx
	jge .Ls3_k_done

	# E[i][k]
	movsd (%r11, %rbx, 8), %xmm1

	# F[k][j] = F[k*nl + j]
	movq %rbx, %r14
	imulq %rdx, %r14
	addq %r13, %r14
	shlq $3, %r14
	lea (%rdi, %r14), %r15
	movsd (%r15), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls3_k

.Ls3_k_done:
	movsd %xmm0, (%r12, %r13, 8)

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
