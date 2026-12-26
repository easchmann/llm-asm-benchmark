	.text
	.globl axpy
	.type axpy, @function
axpy:
	# System V AMD64 ABI:
	#   %rdi = n (long)
	#   %xmm0 = a (double)
	#   %rsi = x (const double *)
	#   %rdx = y (double *)

	# If n == 0, we can return early (though problem states n >= 1, safe to handle)
	testl %edi, %edi
	jle .Laxpy_done

	movq %rsi, %r8      # r8 = x
	movq %rdx, %r9      # r9 = y
	movq %rdi, %r10     # r10 = n
	movsd (%rsi), %xmm1 # not needed, we'll load a into a register properly

	# Load 'a' from xmm0 into a dedicated register for FMA/multiply-add
	movsd %xmm0, %xmm2  # xmm2 = a

	# We'll process elements. Since n is runtime and can be small,
	# we do a simple loop. We can use SIMD to process 2 doubles at a time
	# using SSE2. Since n might be odd, we handle remainder.

	# Actually, let's use a loop that processes 2 elements at a time when possible.
	# But for simplicity and correctness, let's just do a scalar loop first,
	# then optimize. However, the problem allows SSE2/AVX/AVX2, so let's use
	# SIMD where beneficial.

	# Approach: 
	# 1. Process pairs of elements using SIMD (xmm = 2 doubles)
	# 2. Handle remaining single element if n is odd

	# We'll use %xmm2 to hold 'a' (broadcast or just reuse)
	# For 2 doubles: load x[i], x[i+1] into xmm3, multiply by a, add y[i], y[i+1]

	# Let's set up:
	#   %r8 = x pointer
	#   %r9 = y pointer  
	#   %r10 = remaining count
	#   %xmm2 = a (as double in low 64 bits, but we need it in both halves for SIMD)

	# For SIMD multiply, we need 'a' broadcast to both lanes.
	# We can use unpcklpd to duplicate a.
	movsd %xmm0, %xmm3  # xmm3 low = a, high = garbage
	unpcklpd %xmm3, %xmm3  # xmm3 = [a, a]

.Laxpy_loop:
	cmpq $2, %r10
	jb .Laxpy_tail

	# Process 2 elements
	movupd (%r8), %xmm4      # xmm4 = [x[i], x[i+1]]
	mulpd %xmm3, %xmm4       # xmm4 = [a*x[i], a*x[i+1]]
	addpd (%r9), %xmm4       # xmm4 = [a*x[i]+y[i], a*x[i+1]+y[i+1]]
	movupd %xmm4, (%r9)      # store

	addq $16, %r8
	addq $16, %r9
	subq $2, %r10
	jmp .Laxpy_loop

.Laxpy_tail:
	testq $1, %r10
	jz .Laxpy_done

	# Process 1 remaining element
	movsd (%r8), %xmm4
	mulsd %xmm2, %xmm4
	addsd (%r9), %xmm4
	movsd %xmm4, (%r9)

.Laxpy_done:
	ret
	.size axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
