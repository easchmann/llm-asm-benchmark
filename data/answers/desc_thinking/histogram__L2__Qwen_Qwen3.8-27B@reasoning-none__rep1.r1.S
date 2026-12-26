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

	# Save original arguments
	mov	r12, rdi		# r12 = n
	mov	r13, rsi		# r13 = data
	mov	r14, rdx		# r14 = nbins
	mov	r15, rcx		# r15 = hist

	# Initialize hist[0..nbins-1] to 0
	mov	rax, r15		# rax = hist pointer
	mov	rcx, r14		# rcx = nbins (count)
	xor	edi, edi		# edi = 0 (value to store)
	rep	stosq

	# Check if n == 0
	cmp	r12, $0
	jle	done

	# Process data: for each element, increment hist[data[i]]
	mov	rbx, $0		# rbx = index i = 0

loop:
	cmp	rbx, r12
	jge	done

	# Load data[rbx]
	mov	rax, [r13 + rbx*8]
	# rax = data[rbx], which is in [0, nbins-1]

	# Increment hist[rax]
	lock	incq [r15 + rax*8]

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
