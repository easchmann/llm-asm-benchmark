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
	# Stack: A(rsp+8), B(rsp+16), F(rsp+24), C(rsp+32), D(rsp+40), G(rsp+48)
	movq	%rdi, %r11   # ni
	movq	%rsi, %r10   # nj
	movq	%rdx, %rbx   # nk
	movq	%rcx, %r14   # nl
	movq	%r8, %r15    # nm
	movq	%r9, %r12    # E
	movq	8(%rsp), %r13    # A
	movq	16(%rsp), %rax   # B
	movq	24(%rsp), %rcx   # F
	movq	32(%rsp), %rdi   # C
	movq	40(%rsp), %rsi   # D
	movq	48(%rsp), %rdx   # G

	vxorpd	%xmm0, %xmm0

	# ===== E = A * B =====
	# E(ni x nj), A(ni x nk), B(nk x nj)
	movq	%rax, %r8  # r8 = B base
	movq	$0, %rax   # rax = i
.L1_row:
	cmpq	%r11, %rax
	jge	.L1_done
	# Zero row i of E
	movq	%rax, %rcx
	imulq	%r10, %rcx
	shlq	$3, %rcx
	lea	(%r12, %rcx), %rcx  # rcx = &E[i][0]
	movq	%r10, %rbp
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
	movq	$0, %rbp
.L1_k:
	cmpq	%rbx, %rbp
	jge	.L1_nrow
	# A[i][k]
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	addq	%rbp, %rcx
	shlq	$3, %rcx
	movsd	(%r13, %rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# B[k] pointer
	movq	%rbp, %rcx
	imulq	%r10, %rcx
	shlq	$3, %rcx
	lea	(%r8, %rcx), %rcx  # rcx = &B[k][0]
	# E[i] pointer
	movq	%rax, %rdi
	imulq	%r10, %rdi
	shlq	$3, %rdi
	lea	(%r12, %rdi), %rdi  # rdi = &E[i][0]
	# Vector part
	movq	%r10, %rdi
	andq	$-4, %rdi
	movq	%rdi, %rsi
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
	vmulpd	%ymm0, %xmm1, %xmm1  # wrong, need vmulsd with ymm0
.L1_ndone:
	addq	$1, %rbp
	jmp	.L1_k
.L1_nrow:
	addq	$1, %rax
	jmp	.L1_row
.L1_done:

	# ===== F = C * D =====
	# F(nj x nl), C(nj x nm), D(nm x nl)
	movq	$0, %rax   # rax = i
.L2_row:
	cmpq	%r10, %rax
	jge	.L2_done
	# Zero row i of F
	movq	%rax, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%rcx, %rax, 0), %rcx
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
	movq	$0, %rbp
.L2_k:
	cmpq	%r15, %rbp
	jge	.L2_nrow
	# C[i][k]
	movq	%rax, %rcx
	imulq	%r15, %rcx
	addq	%rbp, %rcx
	shlq	$3, %rcx
	movsd	(%rdi, %rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# D[k]
	movq	%rbp, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%rsi, %rcx), %rcx
	# F[i]
	movq	%rax, %rdi
	imulq	%r14, %rdi
	shlq	$3, %rdi
	lea	(%rcx, %rdi, 0), %rdi
	movq	%r14, %rdi
	andq	$-4, %rdi
	movq	%rdi, %rsi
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
.L2_ndone:
	addq	$1, %rbp
	jmp	.L2_k
.L2_nrow:
	addq	$1, %rax
	jmp	.L2_row
.L2_done:

	# ===== G = E * F =====
	# G(ni x nl), E(ni x nj), F(nj x nl)
	movq	$0, %rax
.L3_row:
	cmpq	%r11, %rax
	jge	.L3_done
	# Zero row i of G
	movq	%rax, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%rdx, %rcx), %rcx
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
	movq	$0, %rbp
.L3_k:
	cmpq	%r10, %rbp
	jge	.L3_nrow
	# E[i][k]
	movq	%rax, %rcx
	imulq	%r10, %rcx
	addq	%rbp, %rcx
	shlq	$3, %rcx
	movsd	(%r12, %rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# F[k]
	movq	%rbp, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	lea	(%rcx, %rdi, 0), %rcx
	# G[i]
	movq	%rax, %rdi
	imulq	%r14, %rdi
	shlq	$3, %rdi
	lea	(%rdx, %rdi), %rdi
	movq	%r14, %rsi
	andq	$-4, %rsi
	movq	%rsi, %rdx
.L3_vec:
	cmpq	$0, %rdx
	jle	.L3_scal
	vmovupd	(%rcx, %rdx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi, %rdx, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi, %rdx, 8)
	addq	$4, %rdx
	jmp	.L3_vec
.L3_scal:
	cmpq	%r14, %rdx
	jge	.L3_ndone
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
