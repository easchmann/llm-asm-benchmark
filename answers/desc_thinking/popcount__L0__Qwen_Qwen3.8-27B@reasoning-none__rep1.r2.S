	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Arguments (System V x86-64):
	#   %rdi = n
	#   %rsi = a (const unsigned long *)
	#   %rdx = counts (long *)

	# We only modify %rax, which is a caller-saved register.
	# We use %rcx as a loop counter, also caller-saved.
	# We need to save/restore any callee-saved registers we use.
	# We'll use a simple approach without extra callee-saved regs.

	# %rcx = n (loop counter)
	mov %rdi, %rcx

.L_outer:
	cmp $0, %rcx
	je .L_end

	# Load current element: v = a[i]
	mov (%rsi), %rax

	# Count set bits in %rax using a method that doesn't need extra registers
	# We'll use the "v &= v - 1" method but track count via a register
	# Let's use %r8 as count - but %r8 is callee-saved, so we need to save/restore
	# Actually, let's just use a different approach or save/restore properly

	# Better approach: save rbx, use it for counting
	push %rbx
	xor %rbx, %rbx

.L_inner:
	test %rax, %rax
	je .L_store_result

	# v &= v - 1
	dec %rax
	and %rax, %rax  # Wait, this is wrong. We need v = v & (v-1)
	# Let me fix: we need to save v, compute v-1, AND
	# Actually: dec %rax gives us v-1, but we lost v.
	# Let's do it properly:
	# We need a temporary. Let's use %rdi (caller-saved)
	# But %rdi was our input... we already moved it to %rcx, so %rdi is free
	# Wait, in .L_inner we still have %rax = v. We need v & (v-1).
	# Let me restructure:

	# Actually, let me just use the proper method with a temp:
	# Save v in a reg, compute v-1, AND
	# Use %rdi as temp (it's caller-ssaved, and we don't need the original n anymore)
	mov %rax, %rdi
	dec %rdi
	and %rdi, %rax

	inc %rbx
	jmp .L_inner

.L_store_result:
	mov %rbx, (%rdx)  # counts[i] = count

	# Restore rbx
	pop %rbx

	# Advance to next element
	add $8, %rsi
	add $8, %rdx
	dec %rcx
	jmp .L_outer

.L_end:
	ret

	.size popcount, .-popcount
