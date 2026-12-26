	.text
	.globl mm3
	.type mm3, @function
	.p2align 4

mm3:
	# System V x86-64 calling convention:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# [stack+0]=A, [stack+8]=B, [stack+16]=F, [stack+24]=C, [stack+32]=D, [stack+40]=G

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	movq	%rsp, %rbp
	andq	$-32, %rsp

	# Save arguments in callee-saved registers and local memory
	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
	# A=[rbp+48], B=[rbp+56], F=[rbp+64], C=[rbp+72], D=[rbp+80], G=[rbp+88]
	
	# Use callee-saved registers for pointers
	# r12 = A, r13 = B, r14 = F, r15 = C
	# We need D and G too. Let's use rbx for D, and save G in a local.
	
	# Actually, let's just use local memory for all pointers to keep it simple.
	
	# Save stack arguments to local memory (above the 32-byte aligned rsp)
	# Original stack: rbp points to saved rbp
	# Stack args are at original_rbp+16 (since rbp was pushed, and there were 5 other pushes before rbp)
	# Wait: push rbx, r12, r13, r14, r15, rbp -> 6 pushes = 48 bytes
	# So original_rsp = rbp + 48
	# Stack args start at original_rsp + 0 = rbp + 48
	
	# Let me re-examine. After:
	# pushq %rbx   # rsp -= 8
	# pushq %r12   # rsp -= 8
	# pushq %r13   # rsp -= 8
	# pushq %r14   # rsp -= 8
	# pushq %r15   # rsp -= 8
	# pushq %rbp   # rsp -= 8, rbp = new rsp
	# andq $-32, %rsp  # aligns rsp down
	
	# The 6 pushed registers are at:
	# rbp+0  = saved rbp
	# rbp+8  = saved r15
	# rbp+16 = saved r14
	# rbp+24 = saved r13
	# rbp+32 = saved r12
	# rbp+40 = saved rbx
	# The stack arguments are at the original stack location, which was (rbp before push) = rbp + 48
	# So A is at rbp+48, B at rbp+56, F at rbp+64, C at rbp+72, D at rbp+80, G at rbp+88
	
	movq	%rdi, 0(%rbp)   # ni
	movq	%rsi, 8(%rbp)   # nj
	movq	%rdx, 16(%rbp)  # nk
	movq	%rcx, 24(%rbp)  # nl
	movq	%r8,  32(%rbp)  # nm
	movq	%r9,  40(%rbp)  # E
	movq	%rbp, %r11      # temp
	movq	48(%r11), 48(%rbp)   # A
	movq	56(%r11), 56(%rbp)   # B
	movq	64(%r11), 64(%rbp)   # F
	movq	72(%r11), 72(%rbp)   # C
	movq	80(%r11), 80(%rbp)   # D
	movq	88(%r11), 88(%rbp)   # G
	
	# Load into registers
	movq	0(%rbp),  %rdi     # ni
	movq	8(%rbp),  %rsi     # nj
	movq	16(%rbp), %rdx     # nk
	movq	24(%rbp), %rcx     # nl
	movq	32(%rbp), %r8      # nm
	movq	40(%rbp), %r9      # E
	movq	48(%rbp), %r12     # A
	movq	56(%rbp), %r13     # B
	movq	64(%rbp), %r14     # F
	movq	72(%rbp), %r15     # C
	movq	80(%rbp), %rbx     # D
	movq	88(%rbp), %r10     # G

	# ===== GEMM1: E = A * B =====
	# E[i][j] = sum over k of A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	movq	$0, %r10
.Lg1i:
	movq	%r10, %r11          # i
	movq	$0, %r12            # j
.Lg1j:
	# Compute E[i][j]
	movsd	$0.0, %xmm0        # accumulator
	movq	%r11, %r13          # k loop
	movq	$0, %r14
.Lg1k:
	# A[i][k] at A + (i*nk + k)
	movq	%r11, %rax
	imulq	%rdx, %rax         # i*nk
	addq	%r14, %rax         # + k
	movsd	8(%r12,%rax,8), %xmm1  # A[i][k]
	
	# B[k][j] at B + (k*nj + j)
	movq	%r14, %rax
	imulq	%rsi, %rax         # k*nj
	addq	%r12, %rax         # + j
	movsd	8(%r13,%rax,8), %xmm2  # B[k][j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r14
	cmpq	%rdx, %r14
	jl	.Lg1k
	
	# Store E[i][j] at E + (i*nj + j)
	movq	%r11, %rax
	imulq	%rsi, %rax         # i*nj
	addq	%r12, %rax         # + j
	movsd	%xmm0, 8(%r9,%rax,8)
	
	addq	$1, %r12
	cmpq	%rsi, %r12
	jl	.Lg1j
	
	addq	$1, %r10
	cmpq	%rdi, %r10
	jl	.Lg1i

	# ===== GEMM2: F = C * D =====
	# F[i][j] = sum over k of C[i][k] * D[k][j]
	# C is nj x nm, D is nm x nl, F is nj x nl
	movq	$0, %r10
.Lg2i:
	movq	%r10, %r11          # i
	movq	$0, %r12            # j
.Lg2j:
	# Compute F[i][j]
	movsd	$0.0, %xmm0
	movq	%r11, %r13          # k loop
	movq	$0, %r14
.Lg2k:
	# C[i][k] at C + (i*nm + k)
	movq	%r11, %rax
	imulq	%r8, %rax          # i*nm
	addq	%r14, %rax         # + k
	movsd	8(%r15,%rax,8), %xmm1  # C[i][k]
	
	# D[k][j] at D + (k*nl + j)
	movq	%r14, %rax
	imulq	%rcx, %rax         # k*nl
	addq	%r12, %rax         # + j
	movsd	8(%rbx,%rax,8), %xmm2  # D[k][j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r14
	cmpq	%r8, %r14
	jl	.Lg2k
	
	# Store F[i][j] at F + (i*nl + j)
	movq	%r11, %rax
	imulq	%rcx, %rax         # i*nl
	addq	%r12, %rax         # + j
	movsd	%xmm0, 8(%r14,%rax,8)
	
	addq	$1, %r12
	cmpq	%rcx, %r12
	jl	.Lg2j
	
	addq	$1, %r10
	cmpq	%rsi, %r10
	jl	.Lg2i

	# ===== GEMM3: G = E * F =====
	# G[i][j] = sum over k of E[i][k] * F[k][j]
	# E is ni x nj, F is nj x nl, G is ni x nl
	movq	$0, %r10
.Lg3i:
	movq	%r10, %r11          # i
	movq	$0, %r12            # j
.Lg3j:
	# Compute G[i][j]
	movsd	$0.0, %xmm0
	movq	%r11, %r13          # k loop
	movq	$0, %r14
.Lg3k:
	# E[i][k] at E + (i*nj + k)
	movq	%r11, %rax
	imulq	%rsi, %rax         # i*nj
	addq	%r14, %rax         # + k
	movsd	8(%r9,%rax,8), %xmm1  # E[i][k]
	
	# F[k][j] at F + (k*nl + j)
	movq	%r14, %rax
	imulq	%rcx, %rax         # k*nl
	addq	%r12, %rax         # + j
	movsd	8(%r14,%rax,8), %xmm2  # F[k][j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r14
	cmpq	%rsi, %r14
	jl	.Lg3k
	
	# Store G[i][j] at G + (i*nl + j)
	movq	%r11, %rax
	imulq	%rcx, %rax         # i*nl
	addq	%r12, %rax         # + j
	movsd	%xmm0, 8(%r10,%rax,8)
	
	addq	$1, %r12
	cmpq	%rcx, %r12
	jl	.Lg3j
	
	addq	$1, %r10
	cmpq	%rdi, %r10
	jl	.Lg3i

	# Epilogue
	movq	%rbp, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mm3, .-mm3
