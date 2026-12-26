	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# void prefix_sum(long n, const long *a, long *out)
	# System V ABI:
	#   rdi = n
	#   rsi = a
	#   rdx = out
	#   rcx = ? (clobbered by varargs, but we don't use it)
	#
	# We need to compute prefix sum.
	# The sequential nature of prefix sum makes SIMD tricky for the final result,
	# but we can use SIMD for parallel addition if we do a scan.
	#
	# However, a simpler approach: since n is arbitrary, let's just do a sequential
	# loop. This is simple and correct.
	#
	# But the problem says we may use SSE2, AVX, AVX2. Let's try a straightforward
	# scalar loop first, since prefix sum is inherently sequential.
	#
	# Actually, let me think again. A true parallel prefix sum requires more work.
	# For a simple, correct implementation, a scalar loop is fine.
	#
	# Let's do:
	#   s = 0
	#   for i in 0..n-1:
	#       s += a[i]
	#       out[i] = s

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	movq %rdi, %r12      # n
	movq %rsi, %r13      # a
	movq %rdx, %r14      # out

	xorl %ebx, %ebx      # s = 0
	movq $0, %rcx        # i = 0

.Lloop:
	cmpq %r12, %rcx
	jge .Ldone

	movq (%r13, %rcx, 8), %rax
	addq %rax, %rbx
	movq %rbx, (%r14, %rcx, 8)
	incl %rcx
	jmp .Lloop

.Ldone:
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popq %rbp
	ret

	.size prefix_sum, .-prefix_sum
