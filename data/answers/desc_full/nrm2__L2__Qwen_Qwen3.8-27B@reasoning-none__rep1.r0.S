	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# System V calling convention:
	# rdi = n (long)
	# rsi = pointer to x (double*)
	# Return value in xmm0
	
	# Check if n == 1, special case
	cmpq $1, %rdi
	je .Lspecial1

	# We'll compute sum of squares in xmm0
	# Use a loop that processes elements one by one (simple but correct)
	# For better performance, we could vectorize, but let's keep it simple and correct.
	
	# Actually, let's do a simple loop:
	# sum = 0
	# for i = 0 to n-1: sum += x[i] * x[i]
	# return sqrt(sum)
	
	movq %rdi, %rcx		# rcx = n (loop counter)
	leaq 0(,%rsi,8), %rax	# rax = pointer to x[i], initially x[0]
	pxor %xmm0, %xmm0		# sum = 0.0
	pxor %xmm1, %xmm1		# temp register
	
.Lloop:
	movsd (%rax), %xmm1		# xmm1 = x[i]
	mulsd %xmm1, %xmm1		# xmm1 = x[i]^2
	addsd %xmm1, %xmm0		# sum += x[i]^2
	addq $8, %rax			# advance pointer
	decq %rcx				# decrement counter
	jnz .Lloop
	
	sqrtsd %xmm0, %xmm0		# result = sqrt(sum)
	ret

.Lspecial1:
	# n == 1
	movsd (%rsi), %xmm0		# xmm0 = x[0]
	mulsd %xmm0, %xmm0		# xmm0 = x[0]^2
	sqrtsd %xmm0, %xmm0		# result = sqrt(x[0]^2)
	ret

	.size nrm2, .-nrm2
