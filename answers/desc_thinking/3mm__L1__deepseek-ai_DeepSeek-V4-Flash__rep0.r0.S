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
	subq	$40, %rsp

	# Arguments:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8  = nm
	# r9  = E
	# 8(%rbp)  = A
	# 16(%rbp) = B
	# 24(%rbp) = F
	# 32(%rbp) = C
	# 40(%rbp) = D
	# 48(%rbp) = G

	movq	%rdi, -32(%rbp)   # ni
	movq	%rsi, -24(%rbp)   # nj
	movq	%rdx, -16(%rbp)   # nk
	movq	%rcx, -8(%rbp)    # nl
	movq	%r8, -40(%rbp)    # nm

	# --- Step 1: E[i][j] = sum_k A[i][k] * B[k][j] ---
	# E dimensions: ni x nj
	movq	-32(%rbp), %r14   # i loop
	xorl	%r15d, %r15d
.L1_i:
	cmpl	%r14d, %r15d
	jge	.L1_done
	movq	-24(%rbp), %r13   # j loop
	xorl	%r12d, %r12d
.L1_j:
	cmpl	%r13d, %r12d
	jge	.L1_j_done

	# initialize sum = 0
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	-16(%rbp), %r11   # nk
	xorl	%r10d, %r10d

.L1_k:
	cmpl	%r11d, %r10d
	jge	.L1_k_done

	# A[i][k] index: i*nk + k
	movq	-32(%rbp), %rax
	imulq	-16(%rbp), %rax
	addq	%r15, %rax
	shlq	$3, %rax
	addq	8(%rbp), %rax
	movsd	(%rax), %xmm1

	# B[k][j] index: k*nj + j
	movq	%r10, %rax
	imulq	-24(%rbp), %rax
	addq	%r12, %rax
	shlq	$3, %rax
	addq	16(%rbp), %rax
	movsd	(%rax), %xmm2

	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	incq	%r10
	jmp	.L1_k

.L1_k_done:
	# Store in E[i][j]
	movq	-24(%rbp), %rax
	imulq	%r15, %rax
	addq	%r12, %rax
	shlq	$3, %rax
	addq	%r9, %rax
	vmovsd	%xmm0, (%rax)

	incq	%r12
	jmp	.L1_j
.L1_j_done:
	incq	%r15
	jmp	.L1_i
.L1_done:

	# --- Step 2: F[i][j] = sum_k C[i][k] * D[k][j] ---
	# F dims: nj x nl
	movq	-24(%rbp), %r14   # i loop (nj)
	xorl	%r15d, %r15d
.L2_i:
	cmpl	%r14d, %r15d
	jge	.L2_done
	movq	-8(%rbp), %r13    # j loop (nl)
	xorl	%r12d, %r12d
.L2_j:
	cmpl	%r13d, %r12d
	jge	.L2_j_done

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	-40(%rbp), %r11   # nm
	xorl	%r10d, %r10d

.L2_k:
	cmpl	%r11d, %r10d
	jge	.L2_k_done

	# C[i][k] index: i*nm + k
	movq	%r15, %rax
	imulq	-40(%rbp), %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	32(%rbp), %rax
	movsd	(%rax), %xmm1

	# D[k][j] index: k*nl + j
	movq	%r10, %rax
	imulq	-8(%rbp), %rax
	addq	%r12, %rax
	shlq	$3, %rax
	addq	40(%rbp), %rax
	movsd	(%rax), %xmm2

	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	incq	%r10
	jmp	.L2_k
.L2_k_done:
	# store F[i][j]
	movq	-8(%rbp), %rax
	imulq	%r15, %rax
	addq	%r12, %rax
	shlq	$3, %rax
	addq	24(%rbp), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r12
	jmp	.L2_j
.L2_j_done:
	incq	%r15
	jmp	.L2_i
.L2_done:

	# --- Step 3: G[i][j] = sum_k E[i][k] * F[k][j] ---
	# G dims: ni x nl
	movq	-32(%rbp), %r14   # i
	xorl	%r15d, %r15d
.L3_i:
	cmpl	%r14d, %r15d
	jge	.L3_done
	movq	-8(%rbp), %r13    # j (nl)
	xorl	%r12d, %r12d
.L3_j:
	cmpl	%r13d, %r12d
	jge	.L3_j_done

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	-24(%rbp), %r11   # nj
	xorl	%r10d, %r10d

.L3_k:
	cmpl	%r11d, %r10d
	jge	.L3_k_done

	# E[i][k] index: i*nj + k
	movq	-24(%rbp), %rax
	imulq	%r15, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%r9, %rax
	movsd	(%rax), %xmm1

	# F[k][j] index: k*nl + j
	movq	%r10, %rax
	imulq	-8(%rbp), %rax
	addq	%r12, %rax
	shlq	$3, %rax
	addq	24(%rbp), %rax
	movsd	(%rax), %xmm2

	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	incq	%r10
	jmp	.L3_k
.L3_k_done:
	# store G[i][j]
	movq	-8(%rbp), %rax
	imulq	%r15, %rax
	addq	%r12, %rax
	shlq	$3, %rax
	addq	48(%rbp), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r12
	jmp	.L3_j
.L3_j_done:
	incq	%r15
	jmp	.L3_i
.L3_done:

	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3
