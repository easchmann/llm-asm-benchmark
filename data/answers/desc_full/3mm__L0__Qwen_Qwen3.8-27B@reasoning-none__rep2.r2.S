	.text
	.globl mm3
	.type mm3, @function
	.code64

mm3:
	# Prologue
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	# 8 pushes = 64 bytes. rsp is now 64 below original.
	# Original args on stack at:
	#   [rsp+64+0]  = A  (7th arg)
	#   [rsp+64+8]  = B  (8th arg)
	#   [rsp+64+16] = F  (9th arg)
	#   [rsp+64+24] = C  (10th arg)
	#   [rsp+64+32] = D  (11th arg)
	#   [rsp+64+40] = G  (12th arg)
	# So:
	#   A = [rsp+64]
	#   B = [rsp+72]
	#   F = [rsp+80]
	#   C = [rsp+88]
	#   D = [rsp+96]
	#   G = [rsp+104]

	# Register assignments:
	# %r15 = ni
	# %rbx = nj
	# %r12 = nk
	# %r13 = nl
	# %r14 = nm
	# %r10 = E (pointer)
	# %r11 = A (pointer)
	# %r10 = E, then load others as needed

	# Save sizes
	movq	%rdi, %r15		# ni
	movq	%rsi, %rbx		# nj
	movq	%rdx, %r12		# nk
	movq	%rcx, %r13		# nl
	movq	%r8,  %r14		# nm
	movq	%r9,  %r10		# r10 = E

	# Load pointers from stack
	movq	64(%rsp), %r11	# A
	movq	72(%rsp), %rcx	# B (temp, rcx will be reused)
	movq	80(%rsp), %rax	# F (temp)
	movq	88(%rsp), %r10	# No, r10 = E. Let me use different regs.

	# Let me reorganize. I'll load pointers into temporary registers as needed.
	# Keep:
	# r15 = ni
	# rbx = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# r10 = E
	# r11 = A
	# For B, C, D, F, G, I'll load from stack each time or save to stack.

	# Actually, let me just save them to stack-local variables.
	# I'll use the area below current rsp for my own locals.
	# Let me allocate 48 bytes for 6 pointers.
	subq	$48, %rsp
	# Now rsp is 64+48 = 112 below original.
	# Let me just load pointers directly into registers I'll use.

	# I'll use these register assignments for the three phases:
	# Phase 1 (E = A*B): A in r11, B loaded from stack, E in r10
	# Phase 2 (F = C*D): C, D, F loaded from stack
	# Phase 3 (G = E*F): E in r10, F loaded from stack, G loaded from stack

	# For simplicity, let me just load all pointers into registers at the start.
	# I'll use: r11=A, and load others as needed.

	# Let me just write the three phases directly, loading pointers from stack each time.

	# Phase 1: E = A * B
	# E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j]
	movq	%rdi, %r15		# r15 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8,  %r14		# r14 = nm
	movq	%r9,  %r10		# r10 = E
	movq	64(%rsp), %r11	# r11 = A (from stack)

	# i loop
	movq	$0, %rax
.Lp1_i:
	cmpq	%r15, %rax
	jge	.Lp1_done
	# j loop
	movq	$0, %r14
.Lp1_j:
	cmpq	%rbx, %r14
	jge	.Lp1_next_i
	# k loop: compute sum
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lp1_k:
	cmpq	%r12, %rdx
	jge	.Lp1_end_k
	# A[i*nk + k]
	movq	%rax, %rcx
	imulq	%r12, %rcx
	addq	%rdx, %rcx
	shlq	$3, %rcx
	addq	%r11, %rcx
	movsd	(%rcx), %xmm1
	# B[k*nj + j]
	movq	%rdx, %rcx
	imulq	%rbx, %rcx
	addq	%r14, %rcx
	shlq	$3, %rcx
	# B is at [rsp+72+48] = [rsp+120]? Wait, I subtracted 48.
	# Original rsp + 64 (pushes) + 48 (subq) = current rsp is 112 below original.
	# Original stack args were at original_rsp + 0..40 for A..G.
	# With 8 pushes (64 bytes) + subq 48, original [rsp+0] is now at [rsp + 64 + 48] = [rsp+112]
	# So:
	# A = [rsp+112]
	# B = [rsp+120]
	# F = [rsp+128]
	# C = [rsp+136]
	# D = [rsp+144]
	# G = [rsp+152]

	# Let me fix: B is at [rsp+120]
	movq	120(%rsp), %r9
	addq	%r9, %rcx
	movsd	(%rcx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp1_k
.Lp1_end_k:
	# Store E[i*nj + j]
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	addq	%r14, %rcx
	shlq	$3, %rcx
	addq	%r10, %rcx
	movsd	%xmm0, (%rcx)
	incq	%r14
	jmp	.Lp1_j
.Lp1_next_i:
	incq	%rax
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: F = C * D
	# F[i,j] = sum_{k=0}^{nm-1} C[i,k] * D[k,j]
	# C = [rsp+136], D = [rsp+144], F = [rsp+128]
	movq	$0, %rax
.Lp2_i:
	cmpq	%rbx, %rax
	jge	.Lp2_done
	movq	$0, %rcx
.Lp2_j:
	cmpq	%r13, %rcx
	jge	.Lp2_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lp2_k:
	cmpq	%r14, %rdx
	jge	.Lp2_end_k
	# C[i*nm + k]
	movq	%rax, %r11
	imulq	%r14, %r11
	addq	%rdx, %r11
	shlq	$3, %r11
	movq	136(%rsp), %r10
	addq	%r10, %r11
	movsd	(%r11), %xmm1
	# D[k*nl + j]
	movq	%rdx, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	movq	144(%rsp), %r10
	addq	%r10, %r11
	movsd	(%r11), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp2_k
.Lp2_end_k:
	# Store F[i*nl + j]
	movq	%rax, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	movq	128(%rsp), %r10
	addq	%r10, %r11
	movsd	%xmm0, (%r11)
	incq	%rcx
	jmp	.Lp2_j
.Lp2_next_i:
	incq	%rax
	jmp	.Lp2_i
.Lp2_done:

	# Phase 3: G = E * F
	# G[i,j] = sum_{k=0}^{nj-1} E[i,k] * F[k,j]
	# E = r10, F = [rsp+128], G = [rsp+152]
	movq	$0, %rax
.Lp3_i:
	cmpq	%r15, %rax
	jge	.Lp3_done
	movq	$0, %rcx
.Lp3_j:
	cmpq	%r13, %rcx
	jge	.Lp3_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx
.Lp3_k:
	cmpq	%rbx, %rdx
	jge	.Lp3_end_k
	# E[i*nj + k]
	movq	%rax, %r11
	imulq	%rbx, %r11
	addq	%rdx, %r11
	shlq	$3, %r11
	addq	%r10, %r11
	movsd	(%r11), %xmm1
	# F[k*nl + j]
	movq	%rdx, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	movq	128(%rsp), %r10
	addq	%r10, %r11
	movsd	(%r11), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp3_k
.Lp3_end_k:
	# Store G[i*nl + j]
	movq	%rax, %r11
	imulq	%r13, %r11
	addq	%rcx, %r11
	shlq	$3, %r11
	movq	152(%rsp), %r10
	addq	%r10, %r11
	movsd	%xmm0, (%r11)
	incq	%rcx
	jmp	.Lp3_j
.Lp3_next_i:
	incq	%rax
	jmp	.Lp3_i
.Lp3_done:

	# Epilogue
	addq	$48, %rsp
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size mm3, .-mm3
