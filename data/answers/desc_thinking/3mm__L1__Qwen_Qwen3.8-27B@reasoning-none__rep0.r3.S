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
	andq	$-32, %rsp

	# Save all arguments to local stack space
	# Local variables at [rbp + offset]
	# We'll use the space after the aligned rsp
	
	# Stack arguments are at original rsp (before any pushes)
	# original rsp = rbp + 48 (6 pushes of 8 bytes)
	# A is at original_rsp + 0 = rbp + 48
	# B is at rbp + 56
	# F is at rbp + 64
	# C is at rbp + 72
	# D is at rbp + 80
	# G is at rbp + 88
	
	# Let's copy everything to local variables for easy access
	# Use local memory at offsets from rbp (above 0)
	# ni: [rbp+16], nj: [rbp+24], nk: [rbp+32], nl: [rbp+40], nm: [rbp+48], E: [rbp+56]
	# A: [rbp+64], B: [rbp+72], F: [rbp+80], C: [rbp+88], D: [rbp+96], G: [rbp+104]
	
	# But we need space. Let's subtract from rsp to make room.
	subq	$128, %rsp
	
	# Now copy arguments
	# rbp+16 = ni, etc. But we need to be careful with alignment.
	# Let me restructure:
	
	# Actually, let me just use the stack more carefully.
	# After andq $-32, %rsp, rsp is aligned.
	# rbp is at rsp+some offset.
	# The original stack arguments are at rbp+48 (since 6 pushes before rbp).
	
	# Let me just load the stack arguments into callee-saved registers directly.
	# A is at [rbp+48], B at [rbp+56], F at [rbp+64], C at [rbp+72], D at [rbp+80], G at [rbp+88]
	
	# Let me save them all:
	movq	%rdi, -8(%rbp)    # ni
	movq	%rsi, -16(%rbp)   # nj
	movq	%rdx, -24(%rbp)   # nk
	movq	%rcx, -32(%rbp)   # nl
	movq	%r8,  -40(%rbp)   # nm
	movq	%r9,  -48(%rbp)   # E
	movq	48(%rbp), -56(%rbp)  # A
	movq	56(%rbp), -64(%rbp)  # B
	movq	64(%rbp), -72(%rbp)  # F
	movq	72(%rbp), -80(%rbp)  # C
	movq	80(%rbp), -88(%rbp)  # D
	movq	88(%rbp), -96(%rbp)  # G
	
	# Now load into registers
	movq	-8(%rbp),  %rdi     # ni
	movq	-16(%rbp), %rsi     # nj
	movq	-24(%rbp), %rdx     # nk
	movq	-32(%rbp), %rcx     # nl
	movq	-40(%rbp), %r8      # nm
	movq	-48(%rbp), %r9      # E
	movq	-56(%rbp), %r12     # A
	movq	-64(%rbp), %r13     # B
	movq	-72(%rbp), %r14     # F
	movq	-80(%rbp), %r15     # C
	movq	-88(%rbp), %rbx     # D
	movq	-96(%rbp), %r10     # G

	# ===== GEMM1: E = A * B =====
	# E[i][j] = sum over k of A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	movq	$0, %rax
.Lg1i:
	movq	%rax, %r11          # i
	movq	$0, %r12            # j
.Lg1j:
	# Compute E[i][j]
	movsd	$1.0, %xmm0        # We'll use a proper zero. Let me use a different approach.
	# Actually, let's use a constant for zero.
	# We can use an immediate. movsd with an immediate doesn't work well.
	# Let me load from a known location or use xor.
	# For SSE2, we can do:
	movapd	%xmm0, %xmm0
	# But that zeros xmm0. Wait, movapd %xmm0, %xmm0 doesn't work.
	# Let me use:
	# Actually, the simplest is to use a local zero constant.
	# Or I can do:
	movsd	(%rsp), %xmm0   # This might not be zero. Let me set it up.
	# Let me create a zero on the stack.
	# Actually, let me restructure to avoid this issue.
	# I'll use a different approach: initialize with the first element.
	
	# Let me just use a helper:
	# xorps doesn't work for double.
	# Let me use:
	# Actually, in AT&T syntax for gas, I can do:
	# .byte 0x66, 0x0F, 0x57, 0xC0  # xorpd %xmm0, %xmm0
	# But that's ugly. Let me use a different method.
	
	# Actually, let me just compute it properly.
	# For the first element, we can do:
	# E[i][j] = 0.0 initially, then add.
	# Or: E[i][j] = A[i][0]*B[0][j] + ...
	
	# Let me use the approach of initializing to zero using a memory location.
	# I'll store a zero on the stack at entry.
	
	# Let me restart this part more carefully.
	jmp	.Lg1j_cont
.Lg1j_cont:
	# We need to accumulate. Let me use a different strategy.
	# For k=0: acc = A[i][0]*B[0][j]
	# For k>0: acc += A[i][k]*B[k][j]
	
	# Let me use rax for i, rbx for j... but rbx is D.
	# Let me use different registers.
	
	# This is getting messy. Let me rewrite the whole thing more carefully.
	# I'll use a cleaner approach.
	
	# Actually, let me just fix the immediate issue.
	# The problem is `movsd $1.0, %xmm0` - gas doesn't support immediate doubles.
	# I need to either:
	# 1. Use a memory location with the value
	# 2. Use xorpd to zero
	# 3. Use the first element directly
	
	# Let me use approach 3: start with k=0, then loop k=1..nk-1
	
	# But for simplicity and correctness, let me just put a zero on the stack.
	
	# Let me restructure completely.
	jmp	.Lstart_clean

	# This approach is too messy. Let me start over with a clean implementation.
	.size mm3, .-mm3
	.text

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

	# Allocate space for local variables and zero constant
	subq	$64, %rsp
	andq	$-32, %rsp

	# Store a zero double at a known location
	# Use -8(%rbp) for the zero
	movq	$0, -8(%rbp)      # lower 32 bits
	movq	$0, -4(%rbp)      # upper 32 bits
	# So -8(%rbp) contains 0.0 as a double

	# Save all arguments to local stack space
	# Original stack arguments:
	# A at [rbp+48], B at [rbp+56], F at [rbp+64], C at [rbp+72], D at [rbp+80], G at [rbp+88]
	
	# Copy to local variables
	# ni: -16(%rbp), nj: -24(%rbp), nk: -32(%rbp), nl: -40(%rbp), nm: -48(%rbp), E: -56(%rbp)
	# A: -64(%rbp), B: -72(%rbp), F: -80(%rbp), C: -88(%rbp), D: -96(%rbp), G: -104(%rbp)
	
	movq	%rdi, -16(%rbp)   # ni
	movq	%rsi, -24(%rbp)   # nj
	movq	%rdx, -32(%rbp)   # nk
	movq	%rcx, -40(%rbp)   # nl
	movq	%r8,  -48(%rbp)   # nm
	movq	%r9,  -56(%rbp)   # E
	movq	48(%rbp), -64(%rbp)   # A
	movq	56(%rbp), -72(%rbp)   # B
	movq	64(%rbp), -80(%rbp)   # F
	movq	72(%rbp), -88(%rbp)   # C
	movq	80(%rbp), -96(%rbp)   # D
	movq	88(%rbp), -104(%rbp)  # G
	
	# Load into registers
	movq	-16(%rbp),  %rdi     # ni
	movq	-24(%rbp), %rsi     # nj
	movq	-32(%rbp), %rdx     # nk
	movq	-40(%rbp), %rcx     # nl
	movq	-48(%rbp), %r8      # nm
	movq	-56(%rbp), %r9      # E
	movq	-64(%rbp), %r12     # A
	movq	-72(%rbp), %r13     # B
	movq	-80(%rbp), %r14     # F
	movq	-88(%rbp), %r15     # C
	movq	-96(%rbp), %rbx     # D
	movq	-104(%rbp), %r10    # G

	# ===== GEMM1: E = A * B =====
	# E[i][j] = sum over k of A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	movq	$0, %rax
.Lg1i:
	movq	%rax, %r11          # i
	movq	$0, %r12            # j
.Lg1j:
	# Compute E[i][j]
	movsd	-8(%rbp), %xmm0    # accumulator = 0.0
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
	movq	%rax, %r11          # i
	movq	$0, %r12            # j
.Lg2j:
	# Compute F[i][j]
	movsd	-8(%rbp), %xmm0    # accumulator = 0.0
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
	movq	%rax, %r11          # i
	movq	$0, %r12            # j
.Lg3j:
	# Compute G[i][j]
	movsd	-8(%rbp), %xmm0    # accumulator = 0.0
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
