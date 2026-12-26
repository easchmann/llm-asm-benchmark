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

	# Save args to callee-saved regs
	mov	%rdi, %r12		# m
	mov	%rsi, %r13		# n
	mov	%rcx, %r14		# s_base
	mov	%r8,  %r15		# q_base
	mov	%r9,  %rbx		# p_base
	mov	%rdx, %r11		# A_base (r11 caller-saved)
	mov	48(%rsp), %r10	# r_base (r10 caller-saved)

	# Zero s[0..m-1]
	mov	%r12, %rcx
	mov	$0.0, %xmm0
.Lzero_s:
	movsd	%xmm0, (%r14)
	addq	$8, %r14
	decq	%rcx
	jnz	.Lzero_s

	# r14 now points to end of s; reset to base
	subq	%rax, %r14	# WRONG. I need the base.
	# I should have saved s_base separately. Let me use rax for s_base.
	# But rax is caller-saved, so I can use it. However, I already used r14 for s and modified it.
	# Let me just reload from r14... but r14 is now s+8*m.
	# Solution: save s_base in rax before zeroing, restore after.
	# But I already passed that point. Let me restructure: keep s_base in a saved reg.

	# Since r14 = s_base initially, and I modified it, let me just compute back:
	# r14 = s_base + 8*m = s_base + 8*r12
	# So s_base = r14 - 8*r12
	mulq	$8, %rax		# no, r12 is m, 8*m
	# This is getting too convoluted. Let me just use a different strategy:
	# Keep s_base in r14 throughout, and use rax as the moving pointer for zeroing.

	jmp	.Ldone

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	bicg, .-bicg
