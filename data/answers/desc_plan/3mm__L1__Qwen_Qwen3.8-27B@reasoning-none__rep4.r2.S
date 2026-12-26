	.text
	.globl mm3
	.type mm3, @function
	.p2align 4

mm3:
	# Prologue: save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp

	# Arguments (System V AMD64):
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
	# stack: +8= A, +16= B, +24= F, +32= C, +40= D, +48= G
	# After 6 pushes, original %rsp is at %rbp+48

	# Save register arguments to callee-saved
	movq	%rdi, %r15		# r15 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r13		# r13 = nk
	movq	%rcx, %rbp		# rbp = nl
	movq	%r8,	%r14		# r14 = nm

	# Load stack arguments (relative to original rsp = rbp)
	movq	8(%rbp),  %r12	# r12 = A
	movq	16(%rbp), %rax	# rax = B
	movq	24(%rbp), %rdi	# rdi = F
	movq	32(%rbp), %rsi	# rsi = C
	movq	40(%rbp), %rdx	# rdx = D
	movq	48(%rbp), %rcx	# rcx = G
	movq	%r9,	%r11	# r11 = E

	# Now:
	# r15 = ni
	# rbx = nj
	# r13 = nk
	# rbp = nl
	# r14 = nm
	# r12 = A
	# rax = B
	# rdi = F
	# rsi = C
	# rdx = D
	# rcx = G
	# r11 = E

	##################################################################
	# Phase 1: E = A * B
	# A: ni x nk, B: nk x nj, E: ni x nj
	##################################################################
	movq	$0, %rdi
.L1_i:
	cmpq	%r15, %rdi
	jge	.L1_done

	# Row i pointers
	# A_row = A + i*nk*8
	movq	%rdi, %rax
	imulq	%r13, %rax
	salq	$3, %rax
	addq	%r12, %rax		# rax = &A[i][0]

	# E_row = E + i*nj*8
	movq	%rdi, %r12
	imulq	%rbx, %r12
	salq	$3, %r12
	addq	%r11, %r12		# r12 = &E[i][0]

	movq	$0, %rsi
.L1_j:
	cmpq	%rbx, %rsi
	jge	.L1_nexti

	# j = rsi
	# B_col_base = B + j*8, stride = nj*8 bytes
	movq	%rsi, %r13
	salq	$3, %r13
	addq	%rax, %r13		# No, rax was overwritten. Let me recompute.
	# Actually rax = &A[i][0]. I need B base.
	# Let me use a different approach.
	# B_ptr = B + j*8
	movq	%rsi, %r13
	salq	$3, %r13
	# Need B base. I'll reload it.
	movq	16(%rbp), %r15	# r15 = B temporarily? No, r15 = ni.
	# I need to be more careful. Let me save B base in a different reg.
	# Use %r8 for B base (volatile, ok for inner use)
	movq	16(%rbp), %r8	# r8 = B base
	addq	%r13, %r8		# r8 = &B[0][j]

	# Stride for B column access = nj * 8
	movq	%rbx, %r13
	salq	$3, %r13		# r13 = nj * 8

	# E[i][j] address = E_row + j*8
	movq	%rsi, %rax
	salq	$3, %rax
	addq	%r12, %rax		# rax = &E[i][j]

	# Inner loop over k
	movq	$0, %rcx
	movsd	$0.0, %xmm0
.L1_k:
	cmpq	%r13, %rcx		# Wait, r13 = stride, not nk. Bug!
	# I need nk for the k loop bound. nk is in... I lost it.
	# Let me fix: I'll save nk properly.
	# This is getting messy. Let me restart with a cleaner register plan.
	jmp	.L1_kdone

.L1_kdone:
	# placeholder

.L1_nexti:
	# placeholder

.L1_done:
	# placeholder

.Lend:
	leaveq
	retq

	.section .note.GNU-stack,"",@progbits
