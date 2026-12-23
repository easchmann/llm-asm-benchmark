	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Allocate local space for sizes and pointers
	# We'll use:
	#   [rsp+0]  = ni
	#   [rsp+8]  = nj
	#   [rsp+16] = nk
	#   [rsp+24] = nl
	#   [rsp+32] = nm
	#   [rsp+40] = E
	#   [rsp+48] = A
	#   [rsp+56] = B
	#   [rsp+64] = F
	#   [rsp+72] = C
	#   [rsp+80] = D
	#   [rsp+88] = G
	# Total: 96 bytes
	subq	$96, %rsp

	# Save sizes
	movq	%rdi, (%rsp)			# ni
	movq	%rsi, 8(%rsp)			# nj
	movq	%rdx, 16(%rsp)			# nk
	movq	%rcx, 24(%rsp)			# nl
	movq	%r8,  32(%rsp)			# nm

	# Save pointers
	movq	%r9,  40(%rsp)			# E
	# After the 6 pushes (48 bytes) and subq $96, the original stack args are at:
	# Original rsp -> now at rsp + 96 + 48 = rsp + 144
	# A was at orig_rsp + 8  -> now at rsp + 144 + 8  = rsp + 152
	# B was at orig_rsp + 16 -> now at rsp + 144 + 16 = rsp + 160
	# F was at orig_rsp + 24 -> now at rsp + 144 + 24 = rsp + 168
	# C was at orig_rsp + 32 -> now at rsp + 144 + 32 = rsp + 176
	# D was at orig_rsp + 40 -> now at rsp + 144 + 40 = rsp + 184
	# G was at orig_rsp + 48 -> now at rsp + 144 + 48 = rsp + 192
	movq	152(%rsp), %r11		# A
	movq	%r11, 48(%rsp)
	movq	160(%rsp), %r11		# B
	movq	%r11, 56(%rsp)
	movq	168(%rsp), %r11		# F
	movq	%r11, 64(%rsp)
	movq	176(%rsp), %r11		# C
	movq	%r11, 72(%rsp)
	movq	184(%rsp), %r11		# D
	movq	%r11, 80(%rsp)
	movq	192(%rsp), %r11		# G
	movq	%r11, 88(%rsp)

	# ============================================================
	# Product 1: E = A * B
	# E (ni x nj) = A (ni x nk) * B (nk x nj)
	# p = ni, r = nk, q = nj
	# X = E, Y = A, Z = B
	# ============================================================
	# Set up registers
	movq	(%rsp), %r14			# r14 = ni (outer loop count)
	movq	8(%rsp), %r10			# r10 = nj (q)
	movq	16(%rsp), %rbp			# rbp = nk (r, inner loop count)
	movq	40(%rsp), %r13			# r13 = E base
	movq	48(%rsp), %r15			# r15 = A base
	movq	56(%rsp), %r12			# r12 = B base

	movq	$0, %rbx				# rbx = i (row index)

.Lp1_outer:
	# Zero out row i of E: q = nj elements
	# Vector part: 4 at a time
	movq	%r10, %rax
	andq	$-4, %rax
	shrq	$2, %rax				# rax = number of 4-element groups
	testq	%rax, %rax
	jle	.Lp1_zs
	movq	%r13, %r11
	vpxor	%ymm0, %ymm0, %ymm0
.Lp1_zv:
	vmovdqu	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rax
	jne	.Lp1_zv
.Lp1_zs:
	# Scalar tail
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp1_zd
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11		# r11 = &E[i][nj&~3]
	movl	%eax, %ecx				# ecx = nj%4
.Lp1_zsl:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rcx
	jne	.Lp1_zsl
.Lp1_zd:

	# Inner loop: accumulate over k = 0..nk-1
	movq	$0, %r11				# r11 = k
.Lp1_inner:
	# Load A[i][k]: A_base + i*nk + k
	# Compute row offset for A
	movq	16(%rsp), %rcx			# rcx = nk
	imulq	%rbx, %rcx				# rcx = i * nk
	leaq	(%r15,%rcx,8), %r8		# r8 = &A[i][0]
	movsd	(%r8,%r11,8), %xmm0		# xmm0 = A[i][k]
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = broadcast of A[i][k]

	# Compute row k of B: B_base + k*nj
	movq	8(%rsp), %rcx			# rcx = nj
	imulq	%r11, %rcx				# rcx = k * nj
	leaq	(%r12,%rcx,8), %r14		# r14 = &B[k][0]

	# Vector part: 4 columns at a time
	movq	%r10, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx				# rcx = number of 4-element groups
	testq	%rcx, %rcx
	jle	.Lp1_ivs
	movq	%r13, %r11				# r11 = &E[i][0]
	movq	%r14, %r8				# r8 = &B[k][0]
.Lp1_iv:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r11), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11)
	addq	$32, %r11
	addq	$32, %r8
	decq	%rcx
	jne	.Lp1_iv
.Lp1_ivs:
	# Scalar tail
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp1_id
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11		# r11 = &E[i][nj&~3]
	leaq	(%r14,%rcx,8), %r8		# r8 = &B[k][nj&~3]
	movl	%eax, %ecx
.Lp1_ivsl:
	movsd	(%r11), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r11)
	addq	$8, %r11
	addq	$8, %r8
	decq	%rcx
	jne	.Lp1_ivsl
.Lp1_id:
	# Next k
	incq	%r11
	cmpq	%rbp, %r11
	jl	.Lp1_inner

	# Next row i
	incq	%rbx
	addq	%r10, %r13				# r13 += nj (next row of E)
	cmpq	(%rsp), %rbx
	jl	.Lp1_outer

	# ============================================================
	# Product 2: F = C * D
	# F (nj x nl) = C (nj x nm) * D (nm x nl)
	# p = nj, r = nm, q = nl
	# X = F, Y = C, Z = D
	# ============================================================
	movq	8(%rsp), %r14			# r14 = nj
	movq	24(%rsp), %r10			# r10 = nl
	movq	32(%rsp), %rbp			# rbp = nm
	movq	64(%rsp), %r13			# r13 = F base
	movq	72(%rsp), %r15			# r15 = C base
	movq	80(%rsp), %r12			# r12 = D base

	movq	$0, %rbx
.Lp2_outer:
	# Zero out row i of F: q = nl elements
	movq	%r10, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jle	.Lp2_zs
	movq	%r13, %r11
	vpxor	%ymm0, %ymm0, %ymm0
.Lp2_zv:
	vmovdqu	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rax
	jne	.Lp2_zv
.Lp2_zs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp2_zd
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11
	movl	%eax, %ecx
.Lp2_zsl:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rcx
	jne	.Lp2_zsl
.Lp2_zd:

	# Inner loop: accumulate over k = 0..nm-1
	movq	$0, %r11				# r11 = k
.Lp2_inner:
	# Load C[i][k]: C_base + i*nm + k
	movq	32(%rsp), %rcx			# rcx = nm
	imulq	%rbx, %rcx
	leaq	(%r15,%rcx,8), %r8		# r8 = &C[i][0]
	movsd	(%r8,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Compute row k of D: D_base + k*nl
	movq	24(%rsp), %rcx			# rcx = nl
	imulq	%r11, %rcx
	leaq	(%r12,%rcx,8), %r14		# r14 = &D[k][0]

	# Vector part
	movq	%r10, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp2_ivs
	movq	%r13, %r11
	movq	%r14, %r8
.Lp2_iv:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r11), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11)
	addq	$32, %r11
	addq	$32, %r8
	decq	%rcx
	jne	.Lp2_iv
.Lp2_ivs:
	# Scalar tail
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp2_id
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11
	leaq	(%r14,%rcx,8), %r8
	movl	%eax, %ecx
.Lp2_ivsl:
	movsd	(%r11), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r11)
	addq	$8, %r11
	addq	$8, %r8
	decq	%rcx
	jne	.Lp2_ivsl
.Lp2_id:
	incq	%r11
	cmpq	%rbp, %r11
	jl	.Lp2_inner

	incq	%rbx
	addq	%r10, %r13
	cmpq	8(%rsp), %rbx
	jl	.Lp2_outer

	# ============================================================
	# Product 3: G = E * F
	# G (ni x nl) = E (ni x nj) * F (nj x nl)
	# p = ni, r = nj, q = nl
	# X = G, Y = E, Z = F
	# ============================================================
	movq	(%rsp), %r14			# r14 = ni
	movq	24(%rsp), %r10			# r10 = nl
	movq	8(%rsp), %rbp			# rbp = nj
	movq	88(%rsp), %r13			# r13 = G base
	movq	40(%rsp), %r15			# r15 = E base
	movq	64(%rsp), %r12			# r12 = F base

	movq	$0, %rbx
.Lp3_outer:
	# Zero out row i of G: q = nl elements
	movq	%r10, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jle	.Lp3_zs
	movq	%r13, %r11
	vpxor	%ymm0, %ymm0, %ymm0
.Lp3_zv:
	vmovdqu	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rax
	jne	.Lp3_zv
.Lp3_zs:
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp3_zd
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11
	movl	%eax, %ecx
.Lp3_zsl:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rcx
	jne	.Lp3_zsl
.Lp3_zd:

	# Inner loop: accumulate over k = 0..nj-1
	movq	$0, %r11				# r11 = k
.Lp3_inner:
	# Load E[i][k]: E_base + i*nj + k
	movq	8(%rsp), %rcx			# rcx = nj
	imulq	%rbx, %rcx
	leaq	(%r15,%rcx,8), %r8		# r8 = &E[i][0]
	movsd	(%r8,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Compute row k of F: F_base + k*nl
	movq	24(%rsp), %rcx			# rcx = nl
	imulq	%r11, %rcx
	leaq	(%r12,%rcx,8), %r14		# r14 = &F[k][0]

	# Vector part
	movq	%r10, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp3_ivs
	movq	%r13, %r11
	movq	%r14, %r8
.Lp3_iv:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r11), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11)
	addq	$32, %r11
	addq	$32, %r8
	decq	%rcx
	jne	.Lp3_iv
.Lp3_ivs:
	# Scalar tail
	movq	%r10, %rax
	andl	$3, %eax
	testl	%eax, %eax
	je	.Lp3_id
	movq	%r10, %rcx
	andq	$-4, %rcx
	leaq	(%r13,%rcx,8), %r11
	leaq	(%r14,%rcx,8), %r8
	movl	%eax, %ecx
.Lp3_ivsl:
	movsd	(%r11), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r11)
	addq	$8, %r11
	addq	$8, %r8
	decq	%rcx
	jne	.Lp3_ivsl
.Lp3_id:
	incq	%r11
	cmpq	%rbp, %r11
	jl	.Lp3_inner

	incq	%rbx
	addq	%r10, %r13
	cmpq	(%rsp), %rbx
	jl	.Lp3_outer

	# Epilogue
	vzeroupper
	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack, "", %progbits
