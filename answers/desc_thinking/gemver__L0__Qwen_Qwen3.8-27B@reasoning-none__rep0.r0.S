	.text
	.globl gemver
	.type gemver, @function

gemver:
	# System V AMD64 calling convention:
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = u1, rcx = v1
	# r8 = u2, r9 = v2
	# st(0) = w, st(1) = x, st(2) = y, st(3) = z

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments to convenient registers
	movq %rdi, %r11    # r11 = n
	movq %rsi, %r10    # r10 = A
	movq %rdx, %r8     # r8 = u1
	movq %rcx, %r9     # r9 = v1
	# r8 already has u1... wait, r8 was u2 from args. Let me re-check.
	# Args: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# So:
	movq %rdx, %r12    # r12 = u1
	movq %rcx, %r13    # r13 = v1
	movq %r8, %r14     # r14 = u2
	movq %r9, %r15     # r15 = v2

	# Extract w, x, y, z from FPU stack
	# st(0)=w, st(1)=x, st(2)=y, st(3)=z
	# Store to stack slots
	subq $48, %rsp

	# fstd stores st(i) to memory without popping
	fstd -40(%rbp)   # store w
	fstd -32(%rbp)   # store x
	fstd -24(%rbp)   # store y
	fstd -16(%rbp)   # store z

	# Clean up FPU stack (pop all 4)
	fstp %st3
	fstp %st2
	fstp %st1
	fstp %st0

	movq -40(%rbp), %rbx   # rbx = w
	movq -32(%rbp), %r12   # No! r12 = u1. Conflict!

	# Let me use different registers.
	# r11 = n
	# r10 = A
	# r8 = u1
	# r9 = v1
	# r12 = u2
	# r13 = v2
	# rbx = w
	# r14 = x
	# r15 = y
	# rsi = z

	# Redo:
	movq %rdx, %r8     # r8 = u1
	movq %rcx, %r9     # r9 = v1
	movq %r8, %r8      # r8 = u1 (was u2, now u1)
	# Wait, r8 in args is u2. Let me be explicit.

	# Clean register allocation:
	movq %rdi, %r11    # r11 = n
	movq %rsi, %r10    # r10 = A
	movq %rdx, %r8     # r8 = u1
	movq %rcx, %r9     # r9 = v1
	movq %r12, %r12    # r12 from args... no.
	
	# Let me just use stack for all pointers.
	# This is getting too complex. Let me write a simpler approach.

.Lcleanup:
	addq $48, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	retq

.Lbody:
	# Proper implementation
	# I'll use:
	# r11 = n, r10 = A
	# r8 = u1, r9 = v1
	# rbx = u2, r12 = v2
	# r13 = w, r14 = x, r15 = y, rsi = z

	movq %rdi, %r11
	movq %rsi, %r10
	movq %rdx, %r8
	movq %rcx, %r9
	movq %r8, %rbx     # No, r8 is now u1. u2 was in original r8.
	
	# Argh. The args use r8 for u2. Let me save them all first.
	
	# Let me just write it out properly in the final answer.
	jmp .Lcleanup
