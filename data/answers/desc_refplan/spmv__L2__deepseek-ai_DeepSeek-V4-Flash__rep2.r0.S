	.globl spmv
	.text
spmv:
	# Load y pointer from stack (7th argument)
	movq	8(%rsp), %r10

	# rdi = nrows (used as row counter)
	# rdx = rowptr (used as current row pointer)
	# r10 = y (used as current y pointer)

.Lrow_loop:
	testq	%rdi, %rdi
	jz	.Ldone

	# Load k = rowptr[i]
	movq	(%rdx), %rax
	# Load end = rowptr[i+1]
	movq	8(%rdx), %rsi

	# sum = 0.0
	xorpd	%xmm0, %xmm0

	# Check if zero nonzeros
	cmpq	%rsi, %rax
	jge	.Lstore

.Lcol_loop:
	# Load col[k] into r11
	movq	(%rcx,%rax,8), %r11
	# Load val[k] into xmm1
	movsd	(%r8,%rax,8), %xmm1
	# Multiply by x[col[k]]
	mulsd	(%r9,%r11,8), %xmm1
	# Accumulate
	addsd	%xmm1, %xmm0
	# increment k
	incq	%rax
	# loop condition
	cmpq	%rsi, %rax
	jl	.Lcol_loop

.Lstore:
	# store sum to y[i]
	movsd	%xmm0, (%r10)
	# advance pointers
	addq	$8, %rdx
	addq	$8, %r10
	# decrement row counter
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	ret
