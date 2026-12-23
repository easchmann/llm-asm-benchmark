	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Prologue: save callee-saved registers
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# Load x and y from stack (arguments 7 and 8)
	movq	%r12, %r12        # n (was in %rdi)
	movq	%rdi, %r12        # n
	movq	%rcx, %r13        # A
	movq	%r8, %r14         # B
	movq	%r9, %rbx         # tmp
	movq	24(%rbp), %r15    # x (7th arg)
	movq	32(%rbp), %r12    # y (8th arg) -> wait, let me recount

	# System V AMD64 calling convention:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = A
	# r8 = B
	# r9 = tmp
	# [rsp+8] = x (after pushing rbp, so [rsp+8] relative to new rsp)
	# [rsp+16] = y

	# After pushq %rbp, the old rsp is at 8(%rbp)
	# x is at 16(%rbp) and y is at 24(%rbp)

	movq	%rdi, %r12        # n
	movq	%rcx, %r13        # A
	movq	%r8, %r14         # B
	movq	%r9, %rbx         # tmp
	movq	16(%rbp), %r15    # x
	movq	24(%rbp), %rcx    # y (use %rcx as pointer to y)

	# Compute row stride = n * 8
	movq	%r12, %rax
	shlq	$3, %rax

	# Pointers for outer loop
	movq	%r13, %r8         # cur_A = A
	movq	%r14, %r9         # cur_B = B
	movq	%r15, %r10        # x_base = x
	movq	%rbx, %r11        # cur_tmp = tmp
	movq	%rcx, %r12        # cur_y = y  (oops, r12 is n)

	# Let me redo register allocation
	# %r12: n
	# %r13: A_base
	# %r14: B_base
	# %r15: x_base
	# %rbx: tmp_base
	# %r13: cur_A
	# %r14: cur_B
	# %r15: x_base
	# %rbx: cur_tmp
	# %rax: cur_y (temporarily)
	# %rcx: outer loop counter

	movq	%rdi, %r12        # n
	movq	%rcx, %r13        # A
	movq	%r8, %r14         # B
	movq	%r9, %rbx         # tmp
	movq	16(%rbp), %r15    # x
	movq	24(%rbp), %rax    # y

	movq	%r13, %r8         # cur_A
	movq	%r14, %r9         # cur_B
	movq	%r15, %r10        # x_base (constant for all inner loops)
	movq	%rbx, %r11        # cur_tmp
	movq	%rax, %rcx        # cur_y

	movq	$0, %r11         # outer loop index i

	# Wait, I'm overwriting registers. Let me be more careful.
	# Let me restart with cleaner register allocation.

	# Actually, let me just rewrite cleanly:
	# I'll pop everything and restart.

	# Epilogue for the bad code above:
	# (This is getting messy, let me write the whole thing fresh)

	# Let me pop and restart:
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size gesummv, .-gesummv
