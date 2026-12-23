	.text
	.globl gemver
	.type gemver, @function
	.arch avx2

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$256, %rsp

	# ---- Save arguments to local slots ----
	movq	%rdi, -8(%rbp)
	movsd	%xmm0, -16(%rbp)
	movsd	%xmm1, -24(%rbp)
	movq	%rsi, -32(%rbp)
	movq	%rdx, -40(%rbp)
	movq	%rcx, -48(%rbp)
	movq	%r8,  -56(%rbp)
	movq	%r9,  -64(%rbp)
	movq	8(%rbp),  -72(%rbp)
	movq	16(%rbp), -80(%rbp)
	movq	24(%rbp), -88(%rbp)
	movq	32(%rbp), -96(%rbp)

	# ---- Save callee-saved registers ----
	movq	%rbx, -104(%rbp)
	movq	%r12, -112(%rbp)
	movq	%r13, -120(%rbp)
	movq	%r14, -128(%rbp)
	movq	%r15, -136(%rbp)
	movapd	%xmm15, -144(%rbp)
	movapd	%xmm14, -160(%rbp)

	# ---- Load working registers ----
	movq	-8(%rbp),  %r12       # n
	movsd	-16(%rbp), %xmm15    # alpha
	movsd	-24(%rbp), %xmm14    # beta
	movq	-32(%rbp), %r13      # A
	movq	-40(%rbp), %r14      # u1
	movq	-48(%rbp), %r15      # v1
	movq	-56(%rbp), %rbx      # u2
	movq	-64(%rbp), %r10      # v2
	movq	-72(%rbp), %r11      # w
	movq	-80(%rbp), %r8       # x
	movq	-88(%rbp), %r9       # y
	movq	-96(%rbp), %rdi      # z

	# =================================================================
	# Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	# =================================================================
	movq	$0, %rax
.Lp1_i:
	cmpq	%r12, %rax
	jae	.Lp1_done

	# Broadcast u1[i], u2[i]
	movsd	(%r14, %rax, 8), %xmm0
	vbroadcastsd	%xmm0, %ymm5
	movsd	(%rbx, %rax, 8), %xmm1
	vbroadcastsd	%xmm1, %ymm4

	# Row pointer: &A[i*n]
	movq	%r12, %rcx
	imulq	%rax, %rcx
	leaq	(%r13, %rcx, 8), %rsi

	# Vectorized inner loop (4 doubles per iteration)
	movq	%r12, %rcx
	shrq	$2, %rcx
	movq	$0, %rdx
.Lp1_vec:
	testq	%rcx, %rcx
	je	.Lp1_rem
	vmovupd	(%r15, %rdx, 8), %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovupd	(%r10, %rdx, 8), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	(%rsi, %rdx, 8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi, %rdx, 8)
	addq	$4, %rdx
	decq	%rcx
	jne	.Lp1_vec

.Lp1_rem:
	movq	%r12, %rcx
	andq	$3, %rcx
.Lp1_rem_loop:
	testq	%rcx, %rcx
	je	.Lp1_next_i
	movsd	(%r15, %rdx, 8), %xmm0
	mulsd	(%r14, %rax, 8), %xmm0
	movsd	(%r10, %rdx, 8), %xmm1
	mulsd	(%rbx, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	addsd	%xmm1, (%rsi, %rdx, 8)
	incq	%rdx
	decq	%rcx
	jne	.Lp1_rem_loop

.Lp1_next_i:
	incq	%rax
	jmp	.Lp1_i
.Lp1_done:

	# =================================================================
	# Phase 2: x[i] += beta * (A^T * y)[i] + z[i]
	# (A^T * y)[i] = sum_j A[j*n + i] * y[j]
	# Vectorized over i (groups of 4)
	# =================================================================
	movq	%r12, %rcx
	shrq	$2, %rcx
	movq	$0, %rax
.Lp2_i:
	testq	%rcx, %rcx
	je	.Lp2_rem

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	$0, %rdx
.Lp2_j:
	cmpq	%r12, %rdx
	jae	.Lp2_jdone
	movq	%r12, %r11
	imulq	%rdx, %r11
	addq	%rax, %r11
	vmovupd	(%r13, %r11, 8), %ymm1
	movsd	(%r9, %rdx, 8), %xmm2
	vbroadcastsd	%xmm2, %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	incq	%rdx
	jmp	.Lp2_j
.Lp2_jdone:

	vmulpd	%ymm0, %xmm14, %ymm0
	vmovupd	(%rdi, %rax, 8), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	(%r8, %rax, 8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8, %rax, 8)

	addq	$4, %rax
	decq	%rcx
	jmp	.Lp2_i

.Lp2_rem:
	movq	%r12, %rcx
	andq	$3, %rcx
.Lp2_rem_loop:
	testq	%rcx, %rcx
	je	.Lp2_done
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	$0, %rdx
.Lp2_rem_dot:
	cmpq	%r12, %rdx
	jae	.Lp2_rem_dot_done
	movq	%r12, %r11
	imulq	%rdx, %r11
	addq	%rax, %r11
	movsd	(%r9, %rdx, 8), %xmm1
	mulsd	(%r13, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp2_rem_dot
.Lp2_rem_dot_done:
	mulsd	%xmm14, %xmm0
	addsd	(%rdi, %rax, 8), %xmm0
	addsd	%xmm0, (%r8, %rax, 8)
	incq	%rax
	decq	%rcx
	jne	.Lp2_rem_loop
.Lp2_done:

	# =================================================================
	# Phase 3: w[i] += alpha * (A * x)[i]
	# (A * x)[i] = sum_j A[i*n + j] * x[j]
	# Vectorized over j (4 doubles per iteration)
	# =================================================================
	movq	$0, %rax
.Lp3_i:
	cmpq	%r12, %rax
	jae	.Lp3_done

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r12, %rcx
	imulq	%rax, %rcx
	leaq	(%r13, %rcx, 8), %rsi

	movq	%r12, %rcx
	shrq	$2, %rcx
	movq	$0, %rdx
.Lp3_vec:
	testq	%rcx, %rcx
	je	.Lp3_rem
	vmovupd	(%rsi, %rdx, 8), %ymm4
	vmovupd	(%r8, %rdx, 8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0
	addq	$4, %rdx
	decq	%rcx
	jne	.Lp3_vec

.Lp3_rem:
	movq	%r12, %rcx
	andq	$3, %rcx
.Lp3_rem_loop:
	testq	%rcx, %rcx
	je	.Lp3_reduce
	movsd	(%rsi, %rdx, 8), %xmm1
	mulsd	(%r8, %rdx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rdx
	decq	%rcx
	jne	.Lp3_rem_loop

.Lp3_reduce:
	# Horizontal sum of ymm0 = [p0, p1, p2, p3]
	vpermilpd	$1, %ymm0, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	addsd	%xmm1, %xmm0

	mulsd	%xmm15, %xmm0
	addsd	%xmm0, (%r11, %rax, 8)

	incq	%rax
	jmp	.Lp3_i
.Lp3_done:

	# ---- Restore callee-saved registers ----
	vzeroupper
	movapd	-160(%rbp), %xmm14
	movapd	-144(%rbp), %xmm15
	movq	-136(%rbp), %r15
	movq	-128(%rbp), %r14
	movq	-120(%rbp), %r13
	movq	-112(%rbp), %r12
	movq	-104(%rbp), %rbx

	leave
	ret

	.size gemver, .-gemver
