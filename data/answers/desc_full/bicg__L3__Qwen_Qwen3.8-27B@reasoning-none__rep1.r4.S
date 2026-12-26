	.text
	.globl	bicg
	.type	bicg, @function
	.section	.note.GNU-stack,"",@progbits

bicg:
	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save r pointer (7th argument, on stack at original rsp)
	# After 6 pushes, original rsp is at rsp + 48
	movq	48(%rsp), %r15      # r15 = r pointer

	# Save arguments in callee-saved registers
	movq	%rdi, %r12          # r12 = m
	movq	%rsi, %r13          # r13 = n
	movq	%rdx, %r14          # r14 = A
	movq	%rcx, %r13          # Wait, r13 is already n. Let me fix this.
	
	# Let me redo register allocation properly:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = r
	# Need to save: s, q, p, r, and keep m, n, A
	# s is in rcx, q is in r8, p is in r9
	
	# Actually, let me save s, q, p as well
	# rcx = s, r8 = q, r9 = p
	# But r8 and r9 are caller-saved, so I can't use them after the function prologue
	# I need to save them in callee-saved registers
	
	# Let me use:
	# r12 = m
	# r13 = n  
	# r14 = A
	# r15 = r
	# r12 is m, but I need another register for s, q, p
	# I only have 6 callee-saved GPRs: rbx, r12, r13, r14, r15, rbp
	# Let me use rbp too
	
	# Save s, q, p in rbp, rbx, and one of the r1x
	# Actually, I already pushed rbp, rbx, r12, r13, r14, r15
	# So I have 6 slots. Let me use:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = r
	# rbx = stride (m*8)
	# rbp = ?
	
	# I need to save s, q, p. That's 3 more pointers.
	# I can compute stride on the fly, so I don't need to save it permanently
	# Let me save s, q, p in rbx, rbp, and... I'm short one register.
	
	# Alternative: don't save all pointers, recompute as needed
	# s = rcx (caller-saved, can be clobbered)
	# q = r8 (caller-saved)
	# p = r9 (caller-saved)
	# But I can clobber them, so I need to save the values I need
	
	# Let me restart with a cleaner approach
	
	# Pop what I pushed
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
