	.section .text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments: edi = n, rsi = a, rdx = out
	# We'll use a scalar loop for simplicity and correctness.
	# While vectorization is possible, the sequential dependency makes it
	# complex and potentially not faster for this use case.
	movq    %edi, %rcx          # rcx = n (loop counter)
	movq    %rsi, %r8           # r8 = a (input pointer)
	movq    %rdx, %r9           # r9 = out (output pointer)
	xorq    %rax, %rax          # rax = s = 0 (running sum)

	# Check if n is 0 (though spec says n >= 1, but be safe)
	testq   %rcx, %rcx
	je      .done

.tail_loop:
	# Load a[i]
	movq    (%r8), %rdx         # rdx = a[i]
	
	# s += a[i]
	addq    %rdx, %rax          # rax = s + a[i] = new s
	# Store s to out[i]
	movq    %rax, (%r9)         # out[i] = s
	
	# Update pointers
	addq    $8, %r8             # a += 1 element (8 bytes)
	addq    $8, %r9             # out += 1 element (8 bytes)
	
	# Decrement counter
	decq    %rcx
	jne     .tail_loop

.done:
	ret

	.size prefix_sum, .-prefix_sum
