	.section .text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments: edi = n, rsi = a, rdx = out
	# We'll use a scalar loop for simplicity and correctness.
	# While vectorization is possible, the sequential dependency makes it
	# complex and potentially not faster for this use case.
	mov     %edi, %ecx          # rcx = n (loop counter), sign-extend
	mov     %rsi, %r8           # r8 = a (input pointer)
	mov     %rdx, %r9           # r9 = out (output pointer)
	xor     %rax, %rax          # rax = s = 0 (running sum)

	# Check if n is 0 (though spec says n >= 1, but be safe)
	test    %ecx, %ecx
	je      .done

.tail_loop:
	# Load a[i]
	mov     (%r8), %rdx         # rdx = a[i]
	
	# s += a[i]
	add     %rdx, %rax          # rax = s + a[i] = new s
	# Store s to out[i]
	mov     %rax, (%r9)         # out[i] = s
	
	# Update pointers
	add     $8, %r8             # a += 1 element (8 bytes)
	add     $8, %r9             # out += 1 element (8 bytes)
	
	# Decrement counter
	dec     %ecx
	jne     .tail_loop

.done:
	ret

	.size prefix_sum, .-prefix_sum
