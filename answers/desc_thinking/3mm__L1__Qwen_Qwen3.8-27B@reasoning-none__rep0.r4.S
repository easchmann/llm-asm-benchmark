	.text
	.globl mm3
	.type mm3, @function
	.p2align 4

mm3:
	# System V x86-64 calling convention:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	movq	%rsp, %rbp

	# Allocate space for local variables
	subq	$128, %rsp
	andq	$-32, %rsp

	# Store a zero double at a known location on the stack
	# Use offset -8(%rsp) for zero (rsp is aligned)
	movq	$0, -8(%rsp)       # lower 64 bits of zero double
	# Actually, movq writes 8 bytes, so -8(%rsp) to -1(%rsp) is zero
	# The double 0.0 is at -8(%rsp)

	# Save all arguments to local stack space
	# Original stack arguments (before pushes):
	# A at [rbp+48], B at [rbp+56], F at [rbp+64], C at [rbp+72], D at [rbp+80], G at [rbp+88]
	
	# Copy to local variables at fixed offsets from rbp
	# ni: -16(%rbp), nj: -24(%rbp), nk: -32(%rbp), nl: -40(%rbp), nm: -48(%rbp), E: -56(%rbp)
	# A: -64(%rbp), B: -72(%rbp), F: -80(%rbp), C: -88(%rbp), D: -96(%rbp), G: -104(%rbp)
	
	movq	%rdi, -16(%rbp)    # ni
	movq	%rsi, -24(%rbp)    # nj
	movq	%rdx, -32(%rbp)    # nk
	movq	%rcx, -40(%rbp)    # nl
	movq	%r8,  -48(%rbp)    # nm
	movq	%r9,  -56(%rbp)    # E
	movq	48(%rbp), -64(%rbp)   # A
	movq	56(%rbp), -72(%rbp)   # B
	movq	64(%rbp), -80(%rbp)   # F
	movq	72(%rbp), -88(%rbp)   # C
	movq	80(%rbp), -96(%rbp)   # D
	movq	88(%rbp), -104(%rbp)  # G
	
	# Load into callee-saved and other registers
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
	movq	-16(%rbp),  %rdi    # ni
	movq	-24(%rbp),  %rsi    # nj
	movq	-32(%rbp),  %rdx    # nk
	movq	-40(%rbp),  %rcx    # nl
	movq	-48(%rbp),  %r8     # nm
	movq	-56(%rbp),  %r9     # E
	movq	-64(%rbp),  %r12    # A
	movq	-72(%rbp),  %r13    # B
	movq	-80(%rbp),  %r14    # F
	movq	-88(%rbp),  %r15    # C
	movq	-96(%rbp),  %rbx    # D
	movq	-104(%rbp), %r10    # G

	# Zero double is at -8(%rsp), but rsp may have changed.
	# Let's store it at a fixed offset from rbp.
	movq	$0, -112(%rbp)      # zero double at -112(%rbp) to -105(%rbp)

	# ===== GEMM1: E = A * B =====
	# E[i][j] = sum over k of A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	movq	$0, %rax
.Lg1i:
	movq	%rax, %r11          # i = rax
	movq	$0, %r12b           # j = 0
	movzbl	%r12b, %r12
.Lg1j:
	# Compute E[i][j]
	movsd	-112(%rbp), %xmm0 # accumulator = 0.0
	movq	$0, %r14
.Lg1k:
	# A[i][k] at A + (i*nk + k)
	movq	%r11, %rax
	imulq	%rdx, %rax         # i*nk
	addq	%r14, %rax         # + k
	movsd	(%r12,%rax,8), %xmm1  # A[i][k]
	
	# B[k][j] at B + (k*nj + j)
	movq	%r14, %rax
	imulq	%rsi, %rax         # k*nj
	addq	%r12, %rax         # + j
	movsd	(%r13,%rax,8), %xmm2  # B[k][j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r14
	cmpq	%rdx, %r14
	jl	.Lg1k
	
	# Store E[i][j] at E + (i*nj + j)
	movq	%r11, %rax
	imulq	%rsi, %rax         # i*nj
	addq	%r12, %rax         # + j
	movsd	%xmm0, (%r9,%rax,8)
	
	addq	$1, %r12
	cmpq	%rsi, %r12
	jl	.Lg1j
	
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lg1i

	# ===== GEMM2: F = C * D =====
	# F[i][j] = sum over k of C[i][k] * D[k][j]
	# C is nj x nm, D is nm x nl, F is nj x nl
	movq	$0, %rax
.Lg2i:
	movq	%rax, %r11          # i = rax
	movq	$0, %r12
.Lg2j:
	# Compute F[i][j]
	movsd	-112(%rbp), %xmm0 # accumulator = 0.0
	movq	$0, %r14
.Lg2k:
	# C[i][k] at C + (i*nm + k)
	movq	%r11, %rax
	imulq	%r8, %rax          # i*nm
	addq	%r14, %rax         # + k
	movsd	(%r15,%rax,8), %xmm1  # C[i][k]
	
	# D[k][j] at D + (k*nl + j)
	movq	%r14, %rax
	imulq	%rcx, %rax         # k*nl
	addq	%r12, %rax         # + j
	movsd	(%rbx,%rax,8), %xmm2  # D[k][j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r14
	cmpq	%r8, %r14
	jl	.Lg2k
	
	# Store F[i][j] at F + (i*nl + j)
	movq	%r11, %rax
	imulq	%rcx, %rax         # i*nl
	addq	%r12, %rax         # + j
	movsd	%xmm0, (%r14,%rax,8)
	
	addq	$1, %r12
	cmpq	%rcx, %r12
	jl	.Lg2j
	
	addq	$1, %rax
	cmpq	%rsi, %rax
	jl	.Lg2i

	# ===== GEMM3: G = E * F =====
	# G[i][j] = sum over k of E[i][k] * F[k][j]
	# E is ni x nj, F is nj x nl, G is ni x nl
	movq	$0, %rax
.Lg3i:
	movq	%rax, %r11          # i = rax
	movq	$0, %r12
.Lg3j:
	# Compute G[i][j]
	movsd	-112(%rbp), %xmm0 # accumulator = 0.0
	movq	$0, %r14
.Lg3k:
	# E[i][k] at E + (i*nj + k)
	movq	%r11, %rax
	imulq	%rsi, %rax         # i*nj
	addq	%r14, %rax         # + k
	movsd	(%r9,%rax,8), %xmm1  # E[i][k]
	
	# F[k][j] at F + (k*nl + j)
	movq	%r14, %rax
	imulq	%rcx, %rax         # k*nl
	addq	%r12, %rax         # + j
	movsd	(%r14,%rax,8), %xmm2  # F[k][j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r14
	cmpq	%rsi, %r14
	jl	.Lg3k
	
	# Store G[i][j] at G + (i*nl + j)
	movq	%r11, %rax
	imulq	%rcx, %rax         # i*nl
	addq	%r12, %rax         # + j
	movsd	%xmm0, (%r10,%rax,8)
	
	addq	$1, %r12
	cmpq	%rcx, %r12
	jl	.Lg3j
	
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lg3i

	# Epilogue
	leave
	ret

	.size mm3, .-mm3
