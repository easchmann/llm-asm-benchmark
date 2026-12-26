	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments:
	# rdi = n
	# rsi = a (input array)
	# rdx = out (output array)

	# Save callee-saved registers if we use them.
	# In our plan, we only use caller-saved registers, so no push/pop needed.
	# However, let's double check the plan's register usage:
	# rax: running sum (caller-saved)
	# rcx: limit pointer (caller-saved)
	# r8: current a pointer (caller-saved)
	# r9: scratch for a[i] (caller-saved)
	# rdi, rsi, rdx are modified but are caller-saved arguments, so it's fine to clobber them.

	# Initialize sum to 0
	xorl %eax, %eax

	# Set up limit pointer for a
	# limit = a + n * 8
	movq %rsi, %rcx       # rcx = a
	movq %rdi, %r8        # r8 = n (we need n to calculate offset, but we also need rsi for start)
	# Wait, rsi is a. Let's use a different approach to preserve logic clearly.
	# rsi = a
	# rdi = n
	# We want to iterate from a to a + n*8.
	# Let's use r8 as the current pointer for a, and rcx as the limit.
	
	movq %rsi, %r8        # r8 = current pointer to a (starts at a)
	movq %rsi, %rcx       # rcx = a (to calculate limit)
	shlq $3, %rdi         # rdi = n * 8
	addq %rdi, %rcx       # rcx = a + n * 8 (limit)

	# Loop
.L_loop:
	cmpq %rcx, %r8
	jge .L_end

	movq (%r8), %r9       # r9 = a[i]
	addq %r9, %rax        # sum += a[i]
	movq %rax, (%rdx)     # out[i] = sum
	addq $8, %r8          # a_ptr += 8
	addq $8, %rdx         # out_ptr += 8
	jmp .L_loop

.L_end:
	ret
