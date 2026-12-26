	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# System V calling convention:
	# rdi = n (number of elements)
	# rsi = a (input array)
	# rdx = out (output array)
	#
	# n >= 1, a and out do not overlap.
	#
	# We'll use a scalar loop for simplicity and correctness.
	# Prefix sum is inherently sequential, so vectorization is limited.

	# rax = running sum
	# rcx = loop counter (n)
	# r8  = temporary for loading

	mov     rax, 0            # running sum = 0
	mov     rcx, rdi          # rcx = n

.loop:
	mov     r8, [rsi]         # r8 = a[i]
	add     rax, r8           # running sum += a[i]
	mov     [rdx], rax        # out[i] = running sum
	add     rsi, 8            # a += sizeof(long)
	add     rdx, 8            # out += sizeof(long)
	dec     rcx               # i--
	jnz     .loop

	ret

	.size prefix_sum, .-prefix_sum
