	.file	"axpy.S"
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Parameters (System V AMD64 ABI):
	#   rdi = n
	#   rsi = a (double, in memory or register? Actually doubles are passed in xmm registers for C)
	#   Wait, for C calling convention, doubles are passed in xmm0, xmm1.
	#   So: n in rdi, a in xmm0, x in rsi, y in rdx
	#   But wait, the C prototype is: void axpy(long n, double a, const double *x, double *y)
	#   In System V AMD64 ABI:
	#   - Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
	#   - Floating point args: xmm0, xmm1, xmm2, xmm3, ...
	#   The order is: arguments are assigned to registers in order, but integer and FP registers are separate.
	#   For this function: n (long) -> rdi, a (double) -> xmm0, x (pointer) -> rsi, y (pointer) -> rdx
	#   So: rdi = n, xmm0 = a, rsi = x, rdx = y
	
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	movq	%rdi, %r12		# save n
	movsd	%xmm0, -8(%rbp)	# save a on stack (or keep in xmm0)
	movq	%rsi, %r13		# save x
	movq	%rdx, %r14		# save y
	
	# We'll keep a in a register. Let's use xmm1 for a to preserve xmm0 if needed.
	movsd	%xmm0, %xmm1	# xmm1 = a
	
	# Loop: process elements
	# Use scalar loop for simplicity and correctness
	movq	%r12, %rcx		# counter = n
	cmpq	$0, %rcx
	jle	.Ldone_scalar	# if n <= 0, done (but n >= 1 per problem)
	
	# Process elements one by one
	# y[i] = a * x[i] + y[i]
	movq	%r13, %r15		# r15 = x pointer
	movq	%r14, %rbx		# rbx = y pointer
	
.Lloop_scalar:
	movapd	%xmm1, %xmm0	# xmm0 = a
	movsd	(%r15), %xmm2	# xmm2 = x[i]
	mulsd	%xmm0, %xmm2	# xmm2 = a * x[i]
	addsd	(%rbx), %xmm2	# xmm2 = a*x[i] + y[i]
	movsd	%xmm2, (%rbx)	# y[i] = result
	addq	$8, %r15		# x++
	addq	$8, %rbx		# y++
	decq	%rcx
	jne	.Lloop_scalar
	
.Ldone_scalar:
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
