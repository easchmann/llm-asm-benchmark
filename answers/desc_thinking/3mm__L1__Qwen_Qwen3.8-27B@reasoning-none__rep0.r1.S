	.text
	.globl mm3
	.type mm3, @function
	.p2align 4

mm3:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$48, %rsp
	andq	$-32, %rsp

	# Save original stack pointer for later
	movq	%rsp, %rbx

	# Store arguments in local memory
	# ni, nj, nk, nl, nm, E, A, B, F, C, D, G
	movq	%rdi, 48(%rbx)      # ni
	movq	%rsi, 56(%rbx)      # nj
	movq	%rdx, 64(%rbx)      # nk
	movq	%rcx, 72(%rbx)      # nl
	movq	%r8,  80(%rbx)      # nm
	movq	%r9,  88(%rbx)      # E
	movq	(%rdi), 96(%rbx)    # This is wrong, A is passed as pointer argument

	# Let me redo the argument saving properly
	# System V x86-64: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, [stack+0]=A, [stack+8]=B, [stack+16]=F, [stack+24]=C, [stack+32]=D, [stack+40]=G

	# But wait, the function signature is:
	# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
	# So: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, and A,B,F,C,D,G are on the stack

	# Let me save them properly
	movq	%rdi, 48(%rbx)      # ni
	movq	%rsi, 56(%rbx)      # nj
	movq	%rdx, 64(%rbx)      # nk
	movq	%rcx, 72(%rbx)      # nl
	movq	%r8,  80(%rbx)      # nm
	movq	%r9,  88(%rbx)      # E
	# A, B, F, C, D, G are stack arguments
	# They are at the original stack positions. Since we've already pushed registers and adjusted RSP,
	# the stack arguments are at (%rbp) or we can use the original stack frame.

	# Actually, let me just use the stack arguments directly. The stack arguments are at:
	# [original_rsp+0] = A
	# [original_rsp+8] = B
	# [original_rsp+16] = F
	# [original_rsp+24] = C
	# [original_rsp+32] = D
	# [original_rsp+40] = G

	# Since we saved RSP to RBX after alignment, the original RSP is at %rbp
	movq	(%rbp), 96(%rbx)     # A
	movq	8(%rbp), 104(%rbx)   # B
	movq	16(%rbp), 112(%rbx)  # F
	movq	24(%rbp), 120(%rbx)  # C
	movq	32(%rbp), 128(%rbx)  # D
	movq	40(%rbp), 136(%rbx)  # G

	# Load into registers
	movq	48(%rbx), %rdi     # ni
	movq	56(%rbx), %rsi     # nj
	movq	64(%rbx), %rdx     # nk
	movq	72(%rbx), %rcx     # nl
	movq	80(%rbx), %r8      # nm
	movq	88(%rbx), %r9      # E
	movq	96(%rbx), %r12     # A
	movq	104(%rbx), %r13    # B
	movq	112(%rbx), %r14    # F
	movq	120(%rbx), %r15    # C
	movq	128(%rbx), %rbp    # D
	movq	136(%rbx), %rax    # G

	# ===== GEMM1: E = A * B =====
	# E is ni x nj, A is ni x nk, B is nk x nj
	movq	$0, %r10
	jmp	.Lg1it
.Lg1i:
	movq	$0, %r11
	jmp	.Lg1jt
.Lg1j:
	# E[i][j] = sum over k of A[i][k] * B[k][j]
	pxor	%xmm0, %xmm0
	movq	$0, %r12
	jmp	.Lg1kt
.Lg1k:
	# A[i][k] is at A + i*nk + k
	movq	%r10, %rdi
	imulq	%rdx, %rdi
	addq	%r12, %rdi
	movsd	0(%r12,%rdi,8), %xmm1  # r12 = A pointer

	# B[k][j] is at B + k*nj + j
	movq	%r12, %rdi
	imulq	%rsi, %rdi
	addq	%r11, %rdi
	movsd	0(%r13,%rdi,8), %xmm2  # r13 = B pointer

	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r12
.Lg1kt:
	cmpq	%rdx, %r12
	jl	.Lg1k
	# Store E[i][j] = E + i*nj + j
	movq	%r10, %rdi
	imulq	%rsi, %rdi
	addq	%r11, %rdi
	movsd	%xmm0, 0(%r9,%rdi,8)
	addq	$1, %r11
.Lg1jt:
	cmpq	%rsi, %r11
	jl	.Lg1j
	addq	$1, %r10
.Lg1it:
	cmpq	%rdi, %r10
	jl	.Lg1i

	# ===== GEMM2: F = C * D =====
	# F is nj x nl, C is nj x nm, D is nm x nl
	movq	$0, %r10
	jmp	.Lg2it
.Lg2i:
	movq	$0, %r11
	jmp	.Lg2jt
.Lg2j:
	# F[i][j] = sum over k of C[i][k] * D[k][j]
	pxor	%xmm0, %xmm0
	movq	$0, %r12
	jmp	.Lg2kt
.Lg2k:
	# C[i][k] is at C + i*nm + k
	movq	%r10, %rdi
	imulq	%r8, %rdi
	addq	%r12, %rdi
	movsd	0(%r15,%rdi,8), %xmm1  # r15 = C pointer

	# D[k][j] is at D + k*nl + j
	movq	%r12, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movsd	0(%rbp,%rdi,8), %xmm2  # rbp = D pointer

	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r12
.Lg2kt:
	cmpq	%r8, %r12
	jl	.Lg2k
	# Store F[i][j] = F + i*nl + j
	movq	%r10, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movsd	%xmm0, 0(%r14,%rdi,8)
	addq	$1, %r11
.Lg2jt:
	cmpq	%rcx, %r11
	jl	.Lg2j
	addq	$1, %r10
.Lg2it:
	cmpq	%rsi, %r10
	jl	.Lg2i

	# ===== GEMM3: G = E * F =====
	# G is ni x nl, E is ni x nj, F is nj x nl
	movq	$0, %r10
	jmp	.Lg3it
.Lg3i:
	movq	$0, %r11
	jmp	.Lg3jt
.Lg3j:
	# G[i][j] = sum over k of E[i][k] * F[k][j]
	pxor	%xmm0, %xmm0
	movq	$0, %r12
	jmp	.Lg3kt
.Lg3k:
	# E[i][k] is at E + i*nj + k
	movq	%r10, %rdi
	imulq	%rsi, %rdi
	addq	%r12, %rdi
	movsd	0(%r9,%rdi,8), %xmm1   # r9 = E pointer

	# F[k][j] is at F + k*nl + j
	movq	%r12, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movsd	0(%r14,%rdi,8), %xmm2  # r14 = F pointer

	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r12
.Lg3kt:
	cmpq	%rsi, %r12
	jl	.Lg3k
	# Store G[i][j] = G + i*nl + j
	movq	%r10, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movsd	%xmm0, 0(%rax,%rdi,8)
	addq	$1, %r11
.Lg3jt:
	cmpq	%rcx, %r11
	jl	.Lg3j
	addq	$1, %r10
.Lg3it:
	cmpq	%rdi, %r10
	jl	.Lg3i

	addq	$48, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mm3, .-mm3
