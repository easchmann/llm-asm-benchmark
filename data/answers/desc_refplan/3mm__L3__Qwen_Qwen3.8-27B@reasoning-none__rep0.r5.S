	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10

	# Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# Stack after 8 pushes (16*8=128 bytes): 
	# A at rsp+16*8+8 = rsp+136
	# Let's recompute: each push is 8 bytes. 8 pushes = 64 bytes.
	# Entry stack:
	# rsp+0: return addr? No, in System V, the stack at entry has the extra args.
	# The function signature:
	# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
	# 1. ni (rdi)
	# 2. nj (rsi)
	# 3. nk (rdx)
	# 4. nl (rcx)
	# 5. nm (r8)
	# 6. E  (r9)
	# 7. A  (stack + 0)
	# 8. B  (stack + 8)
	# 9. F  (stack + 16)
	# 10. C (stack + 24)
	# 11. D (stack + 32)
	# 12. G (stack + 40)

	# After pushing 8 registers (16 bytes each? No, pushq is 8 bytes each).
	# 8 registers * 8 bytes = 64 bytes.
	# So the stack pointers shift by 64 bytes.
	# Original stack base: rsp_old
	# New stack base: rsp_new = rsp_old - 64
	# A was at rsp_old + 0. Now it's at rsp_new + 64.
	# B was at rsp_old + 8. Now it's at rsp_new + 72.
	# F was at rsp_old + 16. Now it's at rsp_new + 80.
	# C was at rsp_old + 24. Now it's at rsp_new + 88.
	# D was at rsp_old + 32. Now it's at rsp_new + 96.
	# G was at rsp_old + 40. Now it's at rsp_new + 104.

	movq	%rdi, %r11   # ni
	movq	%rsi, %r10   # nj
	movq	%rdx, %rbx   # nk
	movq	%rcx, %r14   # nl
	movq	%r8, %r15    # nm
	movq	%r9, %r12    # E
	movq	64(%rsp), %r13    # A
	movq	72(%rsp), %r9     # B
	movq	80(%rsp), %rax    # F
	movq	88(%rsp), %rcx    # C
	movq	96(%rsp), %rsi    # D
	movq	104(%rsp), %rdx   # G

	vxorpd	%xmm0, %xmm0, %xmm0

	# Helper to zero a row of length N (in rbp) at pointer %rcx
	# Uses xmm0 which is zero.
	# We will inline the zeroing logic to avoid function call overhead and complexity.

	# ===== E = A * B =====
	# E(ni x nj), A(ni x nk), B(nk x nj)
	# r12 = E, r13 = A, r9 = B
	# r11 = ni, r10 = nj, rbx = nk

	movq	%r9, %r8  # r8 = B base
	movq	$0, %rax   # rax = i (row of A/E)
.L1_row:
	cmpq	%r11, %rax
	jge	.L1_done

	# Zero row i of E (length nj = r10)
	movq	%rax, %rcx
	imulq	%r10, %rcx
	shlq	$3, %rcx
	lea	(%r12, %rcx), %rcx  # rcx = &E[i][0]
	movq	%r10, %rbp         # rbp = remaining count
.L1_zero:
	cmpq	$4, %rbp
	jb	.L1_z2
	vmovupd	%xmm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rbp
	jmp	.L1_zero
.L1_z2:
	cmpq	$2, %rbp
	jb	.L1_z1
	vmovupd	%xmm0, (%rcx)
	addq	$16, %rcx
	subq	$2, %rbp
	jmp	.L1_z2
.L1_z1:
	cmpq	$1, %rbp
	jbe	.L1_zd
	movsd	%xmm0, (%rcx)
.L1_zd:

	# k-loop
	movq	$0, %rbp  # rbp = k
.L1_k:
	cmpq	%rbx, %rbp
	jge	.L1_nrow

	# Load A[i][k]
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	addq	%rbp, %rcx
	shlq	$3, %rcx
	movsd	(%r13, %rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Pointer to B[k][0]
	movq	%rbp, %rcx
	imulq	%r10, %rcx
	shlq	$3, %rcx
	lea	(%r8, %rcx), %rcx  # rcx = &B[k][0]

	# Pointer to E[i][0]
	movq	%rax, %rdi
	imulq	%r10, %rdi
	shlq	$3, %rdi
	lea	(%r12, %rdi), %rdi  # rdi = &E[i][0]

	# Vector part (nj multiples of 4)
	movq	%r10, %rsi
	andq	$-4, %rsi
.L1_vec:
	cmpq	$0, %rsi
	jle	.L1_scal
	vmovupd	(%rcx, %rsi, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi, %rsi, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi, %rsi, 8)
	addq	$4, %rsi
	jmp	.L1_vec
.L1_scal:
	cmpq	%r10, %rsi
	jge	.L1_ndone
	movsd	(%rcx, %rsi, 8), %xmm1
	vmovsd	%xmm0, %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	(%rdi, %rsi, 8), %xmm2, %xmm2
	vmovupd	%xmm2, (%rdi, %rsi, 8)
.L1_ndone:
	addq	$1, %rbp
	jmp	.L1_k
.L1_nrow:
	addq	$1, %rax
	jmp	.L1_row
.L1_done:

	# ===== F = C * D =====
	# F(nj x nl), C(nj x nm), D(nm x nl)
	# rax = F, rcx = C, rsi = D
	# r10 = nj, r14 = nl, r15 = nm

	movq	%rcx, %rdi   # rdi = C
	movq	%rsi, %r12   # r12 = D
	movq	%rax, %r8    # r8 = F
	movq	$0, %rax   # rax = i
.L2_row:
	cmpq	%r10, %rax
	jge	.L2_done

	# Zero row i of F (length nl = r14)
	movq	%rax, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%r8, %rcx), %rcx  # rcx = &F[i][0]
	movq	%r14, %rbp
.L2_zero:
	cmpq	$4, %rbp
	jb	.L2_z2
	vmovupd	%xmm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rbp
	jmp	.L2_zero
.L2_z2:
	cmpq	$2, %rbp
	jb	.L2_z1
	vmovupd	%xmm0, (%rcx)
	addq	$16, %rcx
	subq	$2, %rbp
	jmp	.L2_z2
.L2_z1:
	cmpq	$1, %rbp
	jbe	.L2_zd
	movsd	%xmm0, (%rcx)
.L2_zd:

	movq	$0, %rbp  # rbp = k
.L2_k:
	cmpq	%r15, %rbp
	jge	.L2_nrow

	# Load C[i][k]
	movq	%rax, %rcx
	imulq	%r15, %rcx
	addq	%rbp, %rcx
	shlq	$3, %rcx
	movsd	(%rdi, %rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Pointer to D[k][0]
	movq	%rbp, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%r12, %rcx), %rcx  # rcx = &D[k][0]

	# Pointer to F[i][0]
	movq	%rax, %rdi
	imulq	%r14, %rdi
	shlq	$3, %rdi
	lea	(%r8, %rdi), %rdi  # rdi = &F[i][0]

	# Vector part (nl multiples of 4)
	movq	%r14, %rsi
	andq	$-4, %rsi
.L2_vec:
	cmpq	$0, %rsi
	jle	.L2_scal
	vmovupd	(%rcx, %rsi, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi, %rsi, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi, %rsi, 8)
	addq	$4, %rsi
	jmp	.L2_vec
.L2_scal:
	cmpq	%r14, %rsi
	jge	.L2_ndone
	movsd	(%rcx, %rsi, 8), %xmm1
	vmovsd	%xmm0, %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	(%rdi, %rsi, 8), %xmm2, %xmm2
	vmovupd	%xmm2, (%rdi, %rsi, 8)
.L2_ndone:
	addq	$1, %rbp
	jmp	.L2_k
.L2_nrow:
	addq	$1, %rax
	jmp	.L2_row
.L2_done:

	# ===== G = E * F =====
	# G(ni x nl), E(ni x nj), F(nj x nl)
	# r12 = E, r8 = F, rdx = G
	# r11 = ni, r10 = nj, r14 = nl

	movq	$0, %rax
.L3_row:
	cmpq	%r11, %rax
	jge	.L3_done

	# Zero row i of G (length nl = r14)
	movq	%rax, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%rdx, %rcx), %rcx  # rcx = &G[i][0]
	movq	%r14, %rbp
.L3_zero:
	cmpq	$4, %rbp
	jb	.L3_z2
	vmovupd	%xmm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rbp
	jmp	.L3_zero
.L3_z2:
	cmpq	$2, %rbp
	jb	.L3_z1
	vmovupd	%xmm0, (%rcx)
	addq	$16, %rcx
	subq	$2, %rbp
	jmp	.L3_z2
.L3_z1:
	cmpq	$1, %rbp
	jbe	.L3_zd
	movsd	%xmm0, (%rcx)
.L3_zd:

	movq	$0, %rbp  # rbp = k
.L3_k:
	cmpq	%r10, %rbp
	jge	.L3_nrow

	# Load E[i][k]
	movq	%rax, %rcx
	imulq	%r10, %rcx
	addq	%rbp, %rcx
	shlq	$3, %rcx
	movsd	(%r12, %rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Pointer to F[k][0]
	movq	%rbp, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%r8, %rcx), %rcx  # rcx = &F[k][0]

	# Pointer to G[i][0]
	movq	%rax, %rdi
	imulq	%r14, %rdi
	shlq	$3, %rdi
	lea	(%rdx, %rdi), %rdi  # rdi = &G[i][0]

	# Vector part (nl multiples of 4)
	movq	%r14, %rsi
	andq	$-4, %rsi
.L3_vec:
	cmpq	$0, %rsi
	jle	.L3_scal
	vmovupd	(%rcx, %rsi, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi, %rsi, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi, %rsi, 8)
	addq	$4, %rsi
	jmp	.L3_vec
.L3_scal:
	cmpq	%r14, %rsi
	jge	.L3_ndone
	movsd	(%rcx, %rsi, 8), %xmm1
	vmovsd	%xmm0, %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	(%rdi, %rsi, 8), %xmm2, %xmm2
	vmovupd	%xmm2, (%rdi, %rsi, 8)
.L3_ndone:
	addq	$1, %rbp
	jmp	.L3_k
.L3_nrow:
	addq	$1, %rax
	jmp	.L3_row
.L3_done:

	vzeroupper
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
