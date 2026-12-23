	.section .text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
#
# Row-major layout.
# E = A*B : (ni x nj) = (ni x nk)*(nk x nj)
# F = C*D : (nj x nl) = (nj x nm)*(nm x nl)
# G = E*F : (ni x nl) = (ni x nj)*(nj x nl)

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

	# Save all arguments to stack for safe access
	# Let's use local variables at [rbp - offset]
	subq $16, %rsp
	andq $-16, %rsp  # align stack to 16 bytes

	# Store arguments
	movq %rdi, -8(%rbp)    # ni
	movq %rsi, -16(%rbp)   # nj
	movq %rdx, -24(%rbp)   # nk
	movq %rcx, -32(%rbp)   # nl
	movq %r8, -40(%rbp)    # nm
	movq %r9, -48(%rbp)    # E

	# Load stack args (original rsp had them at +8, +16, etc.
	# But we've modified rsp. Let me use rbp-relative where possible,
	# or just load from the original stack before we changed it.
	# Actually, the stack args are at the original rsp. We saved rbp first,
	# then pushed more. The original rsp is at [rbp] since rbp = rsp after push rbp.
	# So original_rsp = rbp
	# A = [rbp+8], B = [rbp+16], F = [rbp+24], C = [rbp+32], D = [rbp+40], G = [rbp+48]

	movq 8(%rbp), -56(%rbp)    # A
	movq 16(%rbp), -64(%rbp)   # B
	movq 24(%rbp), -72(%rbp)   # F
	movq 32(%rbp), -80(%rbp)   # C
	movq 40(%rbp), -88(%rbp)   # D
	movq 48(%rbp), -96(%rbp)   # G

	# ============================================================
	# Step 1: E = A * B
	# ni x nj = (ni x nk) * (nk x nj)
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# A[i][k] at A + i*nk + k
	# B[k][j] at B + k*nj + j
	# E[i][j] at E + i*nj + j
	# ============================================================

	# Load pointers and sizes into registers
	movq -8(%rbp), %rax     # ni
	movq -16(%rbp), %rcx    # nj
	movq -24(%rbp), %rdx    # nk
	movq -48(%rbp), %rsi    # E
	movq -56(%rbp), %rdi    # A
	movq -64(%rbp), %r8     # B

	# We'll use:
	# rax = ni, rcx = nj, rdx = nk
	# rsi = E, rdi = A, r8 = B
	# Loop variables: r10 = i, r11 = j, rbx = k

	movq $0, %r10
.Ls1_i:
	cmpq %rax, %r10
	jge .Ls1_done

	# i = r10
	# Compute base pointers for this i
	# A_row = A + i * nk
	# E_row = E + i * nj

	movq %r10, %r11
	imulq %rdx, %r11        # r11 = i * nk
	lea (%rdi, %r11, 8), %r11  # r11 = A + i*nk (8 bytes per element)

	movq %r10, %r12
	imulq %rcx, %r12        # r12 = i * nj
	lea (%rsi, %r12, 8), %r12  # r12 = E + i*nj

	movq $0, %r13           # j = 0
.Ls1_j:
	cmpq %rcx, %r13
	jge .Ls1_next_i

	# j = r13
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# Use scalar double accumulation in xmm0

	pxor %xmm0, %xmm0       # sum = 0

	movq $0, %rbx           # k = 0
.Ls1_k:
	cmpq %rdx, %rbx
	jge .Ls1_k_done

	# A[i][k] = A_row[k] = r11[rbx]
	movsd (%r11, %rbx, 8), %xmm1

	# B[k][j] = B[k*nj + j]
	# offset = rbx * rcx + r13
	movq %rbx, %r14
	imulq %rcx, %r14
	addq %r13, %r14
	# B is in r8, double array
	movsd (%r8, %r14, 8), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls1_k

.Ls1_k_done:
	# Store to E[i][j] = E_row[j] = r12[r13]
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
	# C[i][k] at C + i*nm + k
	# D[k][j] at D + k*nl + j
	# F[i][j] at F + i*nl + j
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
	# C_row = C + i * nm
	# F_row = F + i * nl

	movq %r10, %r11
	imulq %rdx, %r11        # r11 = i * nm
	lea (%rdi, %r11, 8), %r11  # r11 = C + i*nm

	movq %r10, %r12
	imulq %rax, %r12        # r12 = i * nl
	lea (%rsi, %r12, 8), %r12  # r12 = F + i*nl

	movq $0, %r13           # j = 0
.Ls2_j:
	cmpq %rax, %r13
	jge .Ls2_next_i

	pxor %xmm0, %xmm0

	movq $0, %rbx           # k = 0
.Ls2_k:
	cmpq %rdx, %rbx
	jge .Ls2_k_done

	# C[i][k] = C_row[k] = r11[rbx]
	movsd (%r11, %rbx, 8), %xmm1

	# D[k][j] = D[k*nl + j]
	movq %rbx, %r14
	imulq %rax, %r14
	addq %r13, %r14
	# D is in r8
	movsd (%r8, %r14, 8), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls2_k

.Ls2_k_done:
	# F[i][j] = F_row[j] = r12[r13]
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
	# E[i][k] at E + i*nj + k
	# F[k][j] at F + k*nl + j
	# G[i][j] at G + i*nl + j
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
	# E_row = E + i * nj
	# G_row = G + i * nl

	movq %r10, %r11
	imulq %rcx, %r11        # r11 = i * nj
	lea (%rsi, %r11, 8), %r11  # r11 = E + i*nj

	movq %r10, %r12
	imulq %rdx, %r12        # r12 = i * nl
	lea (%r8, %r12, 8), %r12  # r12 = G + i*nl

	movq $0, %r13           # j = 0
.Ls3_j:
	cmpq %rdx, %r13
	jge .Ls3_next_i

	pxor %xmm0, %xmm0

	movq $0, %rbx           # k = 0
.Ls3_k:
	cmpq %rcx, %rbx
	jge .Ls3_k_done

	# E[i][k] = E_row[k] = r11[rbx]
	movsd (%r11, %rbx, 8), %xmm1

	# F[k][j] = F[k*nl + j]
	movq %rbx, %r14
	imulq %rdx, %r14
	addq %r13, %r14
	# F is in rdi
	movsd (%rdi, %r14, 8), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %rbx
	jmp .Ls3_k

.Ls3_k_done:
	# G[i][j] = G_row[j] = r12[r13]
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
