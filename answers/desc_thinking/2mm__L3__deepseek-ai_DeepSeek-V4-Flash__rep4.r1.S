	.text
	.globl mm2
	.type mm2, @function

# void mm2(
#   long ni,              // rdi
#   long nj,              // rsi
#   long nk,              // rdx
#   long nl,              // rcx
#   double alpha,         // xmm0
#   double beta,          // xmm1
#   double *tmp,          // r8
#   const double *A,      // r9
#   const double *B,      // stack+8
#   const double *C,      // stack+16
#   double *D)            // stack+24

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$128, %rsp

	# Save callee-saved registers
	movq	%rbx, -8(%rbp)
	movq	%r12, -16(%rbp)
	movq	%r13, -24(%rbp)
	movq	%r14, -32(%rbp)
	movq	%r15, -40(%rbp)

	# Save argument registers and stack args
	movq	%rdi, -48(%rbp)		# ni
	movq	%rsi, -56(%rbp)		# nj
	movq	%rdx, -64(%rbp)		# nk
	movq	%rcx, -72(%rbp)		# nl
	movsd	%xmm0, -80(%rbp)	# alpha
	movsd	%xmm1, -88(%rbp)	# beta
	movq	%r8, -96(%rbp)		# tmp
	movq	%r9, -104(%rbp)		# A

	movq	16(%rbp), %rax		# B
	movq	%rax, -112(%rbp)
	movq	24(%rbp), %rax		# C
	movq	%rax, -120(%rbp)
	movq	32(%rbp), %rax		# D
	movq	%rax, -128(%rbp)

	# -----------------------------------------------------------------
	# Step 1: tmp = alpha * (A * B)   (tmp is ni x nj)
	# We'll use triple-loop structure: for i, for k, for j
	# -----------------------------------------------------------------

	movq	-48(%rbp), %r10		# ni
	xorq	%r11, %r11		# i = 0
.L1_outer:
	cmpq	%r10, %r11
	jge	.L1_done

	movq	-56(%rbp), %r12		# nj
	xorq	%r13, %r13		# j = 0

	# Initialize tmp[i][j] = 0 for all j
	# pointer to tmp[i][0]
	movq	-96(%rbp), %rax		# tmp base
	movq	%r11, %r14
	imulq	%r12, %r14		# i * nj
	leaq	(%rax,%r14,8), %r15	# &tmp[i][0]

	movq	%r12, %rcx
	pxor	%xmm2, %xmm2
	xorq	%rdx, %rdx
.L1_zero_loop:
	cmpq	%rcx, %rdx
	jge	.L1_zero_done
	movsd	%xmm2, (%r15,%rdx,8)
	incq	%rdx
	jmp	.L1_zero_loop
.L1_zero_done:

	# Now for k = 0 .. nk-1
	movq	-64(%rbp), %rbx		# nk
	xorq	%r14, %r14		# k = 0
.L1_kloop:
	cmpq	%rbx, %r14
	jge	.L1_k_done

	# For this i,k: update tmp[i][j] += A[i][k] * B[k][j] for all j
	# A[i][k] is at A + i*nk + k
	movq	-104(%rbp), %rax	# A base
	movq	%r11, %rdx
	imulq	-64(%rbp), %rdx		# i*nk
	addq	%r14, %rdx
	movsd	(%rax,%rdx,8), %xmm3	# A[i][k]

	# B[k][j] for j=0..nj-1: B base + k*nj + j
	movq	-112(%rbp), %rax
	movq	%r14, %rdx
	imulq	%r12, %rdx		# k*nj
	leaq	(%rax,%rdx,8), %rcx	# &B[k][0]

	# j loop
	xorq	%rdx, %rdx
.L1_jloop:
	cmpq	%r12, %rdx
	jge	.L1_j_done
	movsd	(%rcx,%rdx,8), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r15,%rdx,8), %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, (%r15,%rdx,8)
	incq	%rdx
	jmp	.L1_jloop
.L1_j_done:

	incq	%r14
	jmp	.L1_kloop
.L1_k_done:

	# Apply alpha to tmp[i][*]
	movsd	-80(%rbp), %xmm3	# alpha
	xorq	%rdx, %rdx
.L1_alpha_loop:
	cmpq	%r12, %rdx
	jge	.L1_alpha_done
	movsd	(%r15,%rdx,8), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, (%r15,%rdx,8)
	incq	%rdx
	jmp	.L1_alpha_loop
.L1_alpha_done:

	incq	%r11
	jmp	.L1_outer
.L1_done:

	# -----------------------------------------------------------------
	# Step 2: D = beta * D + tmp * C   (tmp: ni x nj, C: nj x nl, D: ni x nl)
	# -----------------------------------------------------------------

	movq	-48(%rbp), %r10		# ni
	xorq	%r11, %r11		# i = 0
.L2_outer:
	cmpq	%r10, %r11
	jge	.L2_done

	movq	-72(%rbp), %r12		# nl
	movq	-56(%rbp), %r13		# nj

	# D[i][*] row pointer
	movq	-128(%rbp), %rax	# D base
	movq	%r11, %rdx
	imulq	%r12, %rdx		# i*nl
	leaq	(%rax,%rdx,8), %r15	# &D[i][0]

	# tmp[i][*] row pointer
	movq	-96(%rbp), %rax
	movq	%r11, %rdx
	imulq	%r13, %rdx		# i*nj
	leaq	(%rax,%rdx,8), %r14	# &tmp[i][0]

	# For each column j_ind = 0..nl-1
	xorq	%rbx, %rbx		# l = 0
.L2_l_loop:
	cmpq	%r12, %rbx
	jge	.L2_l_done

	# Compute sum = sum_{k=0..nj-1} tmp[i][k] * C[k][l]
	pxor	%xmm2, %xmm2		# sum = 0
	xorq	%rdx, %rdx		# k = 0
.L2_k_loop:
	cmpq	%r13, %rdx
	jge	.L2_k_done
	movsd	(%r14,%rdx,8), %xmm3	# tmp[i][k]
	# C[k][l] = C base + k*nl + l
	movq	-120(%rbp), %rax
	movq	%rdx, %rcx
	imulq	%r12, %rcx
	addq	%rbx, %rcx
	movsd	(%rax,%rcx,8), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm2
	incq	%rdx
	jmp	.L2_k_loop
.L2_k_done:

	# D[i][l] = beta * D[i][l] + sum
	movsd	-88(%rbp), %xmm3	# beta
	movsd	(%r15,%rbx,8), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm2, %xmm4
	movsd	%xmm4, (%r15,%rbx,8)

	incq	%rbx
	jmp	.L2_l_loop
.L2_l_done:

	incq	%r11
	jmp	.L2_outer
.L2_done:

	# Restore callee-saved registers
	movq	-8(%rbp), %rbx
	movq	-16(%rbp), %r12
	movq	-24(%rbp), %r13
	movq	-32(%rbp), %r14
	movq	-40(%rbp), %r15

	leave
	ret
	.size mm2, .-mm2
