	.text
	.globl syrk
	.type syrk, @function

syrk:
	# Arguments:
	# %rdi = n
	# %rsi = m
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdx = C
	# %rcx = A

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	# Move alpha and beta to safe XMM registers
	movsd %xmm0, %xmm4		# alpha
	movsd %xmm1, %xmm5		# beta

	# Set up pointers and sizes
	movq %rdi, %r12		# r12 = n
	movq %rsi, %r13		# r13 = m
	movq %rdx, %rbp		# rbp = C
	movq %rcx, %r14		# r14 = A

	# Outer loop: i = 0 to n-1
	movq $0, %rbx			# i = 0

.Louter:
	cmpq %r12, %rbx
	je .Lend

	# A[i] row pointer: A + i * m * 8
	movq %rbx, %r15
	imulq %r13, %r15
	shlq $3, %r15
	addq %r14, %r15		# r15 = A[i] row start

	# C[i] row pointer: C + i * n * 8
	movq %rbx, %r11
	imulq %r12, %r11
	shlq $3, %r11
	addq %rbp, %r11		# r11 = C[i] row start

	# Inner loop: j = 0 to i
	movq $0, %r10			# j = 0

.Linner:
	cmpq %rbx, %r10
	jg .Linner_end

	# C[i][j] address: C[i] + j * 8
	movq %r10, %r9
	shlq $3, %r9
	addq %r11, %r9		# r9 = C[i][j] address

	# A[j] row pointer: A + j * m * 8
	movq %r10, %r8
	imulq %r13, %r8
	shlq $3, %r8
	addq %r14, %r8		# r8 = A[j] row start

	# Compute dot product of A[i] (r15) and A[j] (r8), length m (r13)
	pxor %xmm6, %xmm6		# accumulator = 0.0

	# Setup k-loop pointers and counter
	movq %r15, %r13a		# pointer to A[i][k]
	movq %r8, %r13b		# pointer to A[j][k]
	movq %r13, %r10k		# counter = m

.Lkloop:
	cmpq $0, %r10k
	je .Lkdone

	testq $1, %r10k
	jnz .Lkloop_odd

	# Even: process 2 doubles
	movapd (%r13a), %xmm0
	movapd (%r13b), %xmm1
	mulpd %xmm1, %xmm0
	addpd %xmm0, %xmm6

	addq $16, %r13a
	addq $16, %r13b
	subq $2, %r10k
	jmp .Lkloop

.Lkloop_odd:
	# Odd: process 1 double
	movsd (%r13a), %xmm0
	movsd (%r13b), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm6

	addq $8, %r13a
	addq $8, %r13b
	subq $1, %r10k
	jmp .Lkloop

.Lkdone:
	# Horizontal sum: sum the two lanes of xmm6
	movhpd %xmm6, %xmm7
	addsd %xmm7, %xmm6	# xmm6 = dot product

	# Load C[i][j]
	movsd (%r9), %xmm0		# C[i][j]

	# Compute: alpha * dot + beta * C[i][j]
	mulsd %xmm4, %xmm6		# alpha * dot
	mulsd %xmm5, %xmm0		# beta * C[i][j]
	addsd %xmm0, %xmm6		# result

	# Store back to C[i][j]
	movsd %xmm6, (%r9)

	# Next j
	addq $1, %r10
	jmp .Linner

.Linner_end:
	# Next i
	addq $1, %rbx
	jmp .Louter

.Lend:
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size syrk, .-syrk
