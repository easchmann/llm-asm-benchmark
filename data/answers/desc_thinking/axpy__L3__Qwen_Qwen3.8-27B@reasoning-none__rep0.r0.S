	.file	"axpy.S"
	.text
	.globl	axpy
	.type	axpy,@function

axpy:
	# void axpy(long n, double a, const double *x, double *y)
	# System V AMD64 ABI:
	#   %rdi = n
	#   %xmm0 = a
	#   %rsi = x
	#   %rdx = y

	pushq	%rbp
	movq	%rsp, %rbp

	# Save callee-saved registers we will modify
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Set up pointers and counters
	# %rsi = x, %rdx = y
	# We need to process n doubles.

	# We'll use a loop. Let's handle it with scalar first for simplicity,
	# but we can unroll. Let's just do a simple loop for correctness.
	
	# Actually, let's use SSE to process multiple at once.
	# But to keep it simple and correct, let's do a scalar loop first,
	# then optimize. Given the requirements allow AVX2, let's use SIMD.

	# However, a simple scalar loop is straightforward:
	# for (i = 0; i < n; i++) y[i] += a * x[i];

	# Let's use %r8 as loop counter
	movq	%rdi, %r8		# r8 = n

	# Check if n == 0 (though n >= 1 per spec, but good practice)
	testq	%r8, %r8
	jle	.Laxpy_done

	# We'll loop n times
	# %rsi = x, %rdx = y
	# %xmm0 = a (but we might clobber xmm registers, so let's save a in a register)
	# Actually, we need to multiply a * x[i] and add to y[i].
	# Let's load a into a dedicated xmm register. But we need to be careful with SSE.

	# Let's use a scalar approach with SSE for the multiply:
	# Load a, load x[i], multiply, load y[i], add, store.

	# But a is in %xmm0. Let's keep it there, but we might need to reload it each iteration
	# since we'll be using other xmm registers.

	# Let's do a simple loop:
.Laxpy_loop:
	# Load x[i]
	movsd	(%rsi), %xmm1		# xmm1 = x[i]
	# Multiply by a
	mulsd	%xmm0, %xmm1		# xmm1 = a * x[i]
	# Load y[i]
	addsd	(%rdx), %xmm1		# xmm1 = y[i] + a*x[i]
	# Store to y[i]
	movsd	%xmm1, (%rdx)		# y[i] = xmm1

	# Increment pointers
	addq	$8, %rsi
	addq	$8, %rdx

	# Decrement counter
	decq	%r8
	jne	.Laxpy_loop

.Laxpy_done:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	axpy, .-axpy
	.ident	"GCC: (x86_64) "
	.section	.note.GNU-stack,"",@progbits
