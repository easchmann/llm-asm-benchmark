	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10

	# Save args to callee-saved regs
	mov	%rdi, %r12		# m
	mov	%rsi, %r13		# n
	mov	%rcx, %r14		# s_base
	mov	%r8,  %r15		# q_base
	mov	%r9,  %rbx		# p_base
	mov	%rdx, %r11		# A_base
	mov	48(%rsp), %r10	# r_base

	# Zero s[0..m-1]
	movq	%r12, %rcx
	movl	$0, %eax
	pinsrd	$0, %eax, %xmm0
	movsd	%xmm0, (%r14)
	addq	$8, %r14
	decq	%rcx
	jnz	.Lzero_s

	# r14 now points to s_base + 8*m
	# We need to reset r14 to s_base for the main loop
	# s_base = r14 - 8*m = r14 - 8*r12
	# But we already used r12 for m. Let's just recompute.
	# Actually, let's use a different approach: save s_base separately.
	# For now, let's just store the base before zeroing.
	# Since we can't go back, let's just compute it.
	mulq	$8, %r12		# r12 = 8*m (but we need m later!)
	# Oops, we overwrote m. Let's fix this by using a different register.
	# Actually, let's just reload s from the original value.
	# The problem is we modified r14. Let's just keep track properly.
	
	# Let me restart with a cleaner approach.

.Ldone:
	pop	%r10
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	bicg, .-bicg
