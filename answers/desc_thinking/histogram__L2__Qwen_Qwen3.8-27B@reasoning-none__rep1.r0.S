	.file	"histogram.S"
	.globl histogram
	.type	histogram, @function
	.text

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
	push	rbp
	push	r15
	push	r14
	push	r13
	push	r12
	push	rbx
	push	rbp

	# Initialize hist[0..nbins-1] to 0
	mov	rax, rcx		# rax = hist pointer
	mov	r8, rdx		# r8 = nbins
	cmp	r8, 1
	jle	1f
	# Zero out hist array using rep stosq
	xor	ecx, ecx
	mov	rcx, rdx		# rcx = nbins (count)
	rep stosq
1:
	# Now rcx was clobbered by rep stosq, reload
	# rdi = n, rsi = data, rdx = nbins, rcx = hist

	mov	r12, rdi		# r12 = n
	mov	r13, rsi		# r13 = data
	mov	r14, rdx		# r14 = nbins
	mov	r15, rcx		# r15 = hist

	# Check if n == 0
	cmp	r12, 0
	jle	done

	# Process data: for each element, increment hist[data[i]]
	# Use a simple loop with scalar operations
	# We could use gather but let's keep it simple and correct.
	# Actually, let's try to use some SIMD if possible, but for simplicity
	# and correctness, a scalar loop is fine. However, the problem allows
	# SSE2/AVX/AVX2 so we can use them, but they don't help much for
	# scatter/gather without gather instructions (AVX2 has gather).
	# For correctness and simplicity, let's do a scalar loop.

	mov	rbx, 0		# rbx = index i = 0
	# We'll load data[i], then increment hist[data[i]]

loop:
	cmp	rbx, r12
	jge	done

	# Load data[rbx]
	mov	rax, [r13 + rbx*8]
	# rax = data[rbx], which is in [0, nbins-1]

	# Increment hist[rax]
	lock incq [r15 + rax*8]

	inc	rbx
	jmp	loop

done:
	pop	rbp
	pop	rbx
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret

	.size	histogram, .-histogram
