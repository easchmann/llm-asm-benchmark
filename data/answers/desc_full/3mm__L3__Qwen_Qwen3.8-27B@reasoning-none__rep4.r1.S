	.file	"mm3.S"
	.text
	.globl mm3
	.type	mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G)
#
# System V AMD64 calling convention:
#   arg0:  %rdi = ni
#   arg1:  %rsi = nj
#   arg2:  %rdx = nk
#   arg3:  %rcx = nl
#   arg4:  %r8  = nm
#   arg5:  %r9  = E
#   arg6:  %rsp+8  = A
#   arg7:  %rsp+16 = B
#   arg8:  %rsp+24 = F
#   arg9:  %rsp+32 = C
#   arg10: %rsp+40 = D
#   arg11: %rsp+48 = G

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$16, %rsp		# 16-byte stack frame for alignment

	# Save arguments in callee-saved / free registers
	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %r15		# r15 = nl
	movq	%r8,  %r16		# r16 = nm
	movq	%r9,  %r17		# r17 = E (scratch)
	
	# Load pointer args from stack
	movq	(%rsp),   %r18	# r18 = A
	movq	8(%rsp),  %r19	# r19 = B
	movq	16(%rsp), %r20	# r20 = F (scratch)
	movq	24(%rsp), %r21	# r21 = C
	movq	32(%rsp), %r22	# r22 = D
	movq	40(%rsp), %r23	# r23 = G

# ================================================================
# Step 1: E = A * B
# A: ni x nk, B: nk x nj, E: ni x nj (row-major)
# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
# ================================================================
	movq	$0, %rax		# i = 0
	cmpq	%r12, %rax		# i < ni?
	jge	.L1_done

.L1_i_loop:
	# E_row = E + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%rax, %rcx		# rcx = i
	imulq	%r13, %rcx		# i * nj
	shlq	$3, %rcx
	addq	%r17, %rcx		# rcx = &E[i][0]
	
	movq	%rax, %rdx		# rdx = i
	imulq	%r14, %rdx		# i * nk
	shlq	$3, %rdx
	addq	%r18, %rdx		# rdx = &A[i][0]
	
	# j = 0
	movq	$0, %r8		# j = 0
	cmpq	%r13, %r8		# j < nj?
	jge	.L1_next_i

.L1_j_loop:
	# Compute E[i][j] = sum_k A[i][k] * B[k][j]
	movsd	%zero, %xmm0		# acc = 0.0
	movq	$0, %r9		# k = 0
	cmpq	%r14, %r9		# k < nk?
	jge	.L1_store_j

.L1_k_loop:
	# A[i][k] is at rdx + k*8
	# B[k][j] is at B + (k*nj + j)*8
	movq	%r9, %rcx		# rcx = k
	imulq	%r13, %rcx		# k * nj
	addq	%r8, %rcx		# k * nj + j
	shlq	$3, %rcx
	addq	%r19, %rcx		# rcx = &B[k][j]
	
	movsd	(%rdx), %xmm1		# xmm1 = A[i][k]
	movsd	(%rcx), %xmm2		# xmm2 = B[k][j]
	mulpd	%xmm2, %xmm1		# xmm1 = A[i][k] * B[k][j]
	addpd	%xmm1, %xmm0		# acc += product
	addq	$8, %rdx		# rdx += 8
	incq	%r9
	cmpq	%r14, %r9
	jne	.L1_k_loop

.L1_store_j:
	movq	%rax, %rcx		# rcx = i
	imulq	%r13, %rcx		# i * nj
	addq	%r8, %rcx		# i * nj + j
	shlq	$3, %rcx
	addq	%r17, %rcx		# rcx = &E[i][j]
	movsd	%xmm0, (%rcx)
	
	# Next j
	incq	%r8
	cmpq	%r13, %r8
	jl	.L1_j_loop

.L1_next_i:
	incq	%rax
	cmpq	%r12, %rax
	jl	.L1_i_loop

.L1_done:
	# rax, rcx, rdx, r8, r9, r10, r11 may be clobbered
	# But r12-r23 are callee-saved and still hold our values

# ================================================================
# Step 2: F = C * D
# C: nj x nm, D: nm x nl, F: nj x nl (row-major)
# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
# ================================================================
	movq	$0, %rax		# i = 0
	cmpq	%r13, %rax		# i < nj?
	jge	.L2_done

.L2_i_loop:
	# C_row = C + i * nm * 8
	# F_row = F + i * nl * 8
	movq	%rax, %rcx		# rcx = i
	imulq	%r16, %rcx		# i * nm
	shlq	$3, %rcx
	addq	%r21, %rcx		# rcx = &C[i][0]
	
	# j = 0
	movq	$0, %r8		# j = 0
	cmpq	%r15, %r8		# j < nl?
	jge	.L2_next_i

.L2_j_loop:
	# Compute F[i][j] = sum_k C[i][k] * D[k][j]
	movsd	%zero, %xmm0		# acc = 0.0
	movq	$0, %r9		# k = 0
	cmpq	%r16, %r9		# k < nm?
	jge	.L2_store_j

.L2_k_loop:
	# C[i][k] is at rcx + k*8
	# D[k][j] is at D + (k*nl + j)*8
	movq	%r9, %rdx		# rdx = k
	imulq	%r15, %rdx		# k * nl
	addq	%r8, %rdx		# k * nl + j
	shlq	$3, %rdx
	addq	%r22, %rdx		# rdx = &D[k][j]
	
	movsd	(%rcx), %xmm1		# xmm1 = C[i][k]
	movsd	(%rdx), %xmm2		# xmm2 = D[k][j]
	mulpd	%xmm2, %xmm1		# xmm1 = C[i][k] * D[k][j]
	addpd	%xmm1, %xmm0		# acc += product
	addq	$8, %rcx		# rcx += 8
	incq	%r9
	cmpq	%r16, %r9
	jne	.L2_k_loop

.L2_store_j:
	movq	%rax, %rdx		# rdx = i
	imulq	%r15, %rdx		# i * nl
	addq	%r8, %rdx		# i * nl + j
	shlq	$3, %rdx
	addq	%r20, %rdx		# rdx = &F[i][j]
	movsd	%xmm0, (%rdx)
	
	# Next j
	incq	%r8
	cmpq	%r15, %r8
	jl	.L2_j_loop

.L2_next_i:
	incq	%rax
	cmpq	%r13, %rax
	jl	.L2_i_loop

.L2_done:

# ================================================================
# Step 3: G = E * F
# E: ni x nj, F: nj x nl, G: ni x nl (row-major)
# G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
# ================================================================
	movq	$0, %rax		# i = 0
	cmpq	%r12, %rax		# i < ni?
	jge	.L3_done

.L3_i_loop:
	# E_row = E + i * nj * 8
	movq	%rax, %rcx		# rcx = i
	imulq	%r13, %rcx		# i * nj
	shlq	$3, %rcx
	addq	%r17, %rcx		# rcx = &E[i][0]
	
	# j = 0
	movq	$0, %r8		# j = 0
	cmpq	%r15, %r8		# j < nl?
	jge	.L3_next_i

.L3_j_loop:
	# Compute G[i][j] = sum_k E[i][k] * F[k][j]
	movsd	%zero, %xmm0		# acc = 0.0
	movq	$0, %r9		# k = 0
	cmpq	%r13, %r9		# k < nj?
	jge	.L3_store_j

.L3_k_loop:
	# E[i][k] is at rcx + k*8
	# F[k][j] is at F + (k*nl + j)*8
	movq	%r9, %rdx		# rdx = k
	imulq	%r15, %rdx		# k * nl
	addq	%r8, %rdx		# k * nl + j
	shlq	$3, %rdx
	addq	%r20, %rdx		# rdx = &F[k][j]
	
	movsd	(%rcx), %xmm1		# xmm1 = E[i][k]
	movsd	(%rdx), %xmm2		# xmm2 = F[k][j]
	mulpd	%xmm2, %xmm1		# xmm1 = E[i][k] * F[k][j]
	addpd	%xmm1, %xmm0		# acc += product
	addq	$8, %rcx		# rcx += 8
	incq	%r9
	cmpq	%r13, %r9
	jne	.L3_k_loop

.L3_store_j:
	movq	%rax, %rdx		# rdx = i
	imulq	%r15, %rdx		# i * nl
	addq	%r8, %rdx		# i * nl + j
	shlq	$3, %rdx
	addq	%r23, %rdx		# rdx = &G[i][j]
	movsd	%xmm0, (%rdx)
	
	# Next j
	incq	%r8
	cmpq	%r15, %r8
	jl	.L3_j_loop

.L3_next_i:
	incq	%rax
	cmpq	%r12, %rax
	jl	.L3_i_loop

.L3_done:

	# Restore stack frame
	leave
	ret

	.size mm3, .-mm3
	.section	".note.GNU-stack","",@progbits

	.data
	.zero:
	.long	0
	.long	0
