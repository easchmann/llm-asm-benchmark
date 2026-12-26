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

	# Move alpha and beta to safe registers
	movsd %xmm0, %xmm4
	movsd %xmm1, %xmm5

	# Set up loop variables
	movq %rdi, %r14		# r14 = n
	movq %rsi, %r15		# r15 = m
	movq %rdx, %rbp		# rbp = C
	movq %rcx, %r12		# r12 = A

	# Outer loop: i = 0 to n-1
	movq $0, %rbx		# i

.Louter:
	cmpq %r14, %rbx
	je .Lend

	# Compute A[i] row pointer: A + i * m * 8
	movq %rbx, %r13
	imulq %r15, %r13
	shlq $3, %r13
	addq %r12, %r13		# r13 = A[i] row start

	# Compute C[i] row pointer: C + i * n * 8
	movq %rbx, %r11
	imulq %r14, %r11
	shlq $3, %r11
	addq %rbp, %r11		# r11 = C[i] row start

	# Inner loop: j = 0 to i
	movq $0, %r10		# j

.Linner:
	cmpq %rbx, %r10
	jg .Linner_end		# if j > i, exit inner loop

	# Compute C[i][j] address: C[i] + j * 8
	movq %r10, %r9
	shlq $3, %r9
	addq %r11, %r9		# r9 = C[i][j] address

	# Compute A[j] row pointer: A + j * m * 8
	movq %r10, %r8
	imulq %r15, %r8
	shlq $3, %r8
	addq %r12, %r8		# r8 = A[j] row start

	# Compute dot product of A[i] (r13) and A[j] (r8), length m (r15)
	pxor %xmm6, %xmm6		# accumulator = 0.0

	# Set up k-loop pointers and counter
	movq %r13, %r10_k		# r10_k will be counter, but let's use a different reg
	movq %r13, %r14_tmp	# Can't use r14, it's n. Let me use r11 as temp? No, r11 is C[i].
	# Let me use %r14 and %r15? No, they're n and m.
	# Let me re-think register allocation.
	# r14 = n, r15 = m, rbp = C, r12 = A, rbx = i, r10 = j
	# r13 = A[i] row start
	# r11 = C[i] row start
	# r8 = A[j] row start
	# r9 = C[i][j] address
	# I need two pointers for the k-loop: one for A[i], one for A[j]
	# And a counter for k.
	# Let me use:
	# r14 = pointer to A[i][k]
	# r15 = pointer to A[j][k]  -- Wait, r15 is m.
	# Let me save m to a different register.

	# Let me restart with better register usage.

.Lend:
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

# Correct implementation:

	.text
	.globl syrk
	.type syrk, @function

syrk:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	movsd %xmm0, %xmm4		# alpha
	movsd %xmm1, %xmm5		# beta

	movq %rdi, %r12		# r12 = n
	movq %rsi, %r13		# r13 = m
	movq %rdx, %rbp		# rbp = C
	movq %rcx, %r14		# r14 = A

	movq $0, %rbx		# i = 0

.Louter:
	cmpq %r12, %rbx
	je .Lend

	# A[i] pointer: r14 + i*m*8
	movq %rbx, %r15
	imulq %r13, %r15
	shlq $3, %r15
	addq %r14, %r15		# r15 = A[i] row start

	# C[i] row pointer: rbp + i*n*8
	movq %rbx, %r11
	imulq %r12, %r11
	shlq $3, %r11
	addq %rbp, %r11		# r11 = C[i] row start

	movq $0, %r10		# j = 0

.Linner:
	cmpq %rbx, %r10
	jg .Linner_end

	# C[i][j] = r11 + j*8
	movq %r10, %r9
	shlq $3, %r9
	addq %r11, %r9		# r9 = C[i][j]

	# A[j] pointer: r14 + j*m*8
	movq %r10, %r9
	imulq %r13, %r9
	shlq $3, %r9
	addq %r14, %r9		# r9 = A[j] row start

	# Dot product: A[i] (r15) dot A[j] (r9), length m (r13)
	pxor %xmm6, %xmm6		# accumulator = 0

	movq %r15, %r8		# r8 = ptr A[i]
	movq %r9, %r11		# r11 = ptr A[j]  (overwrites C[i] row, but we don't need it anymore for this j)
	movq %r13, %r10k		# counter = m

.Lkloop:
	cmpq $0, %r10k
	je .Lkdone

	testq $1, %r10k
	jnz .Lkloop_odd

	# Even: do pair
	movapd (%r8), %xmm0
	movapd (%r11), %xmm1
	mulpd %xmm1, %xmm0
	addpd %xmm0, %xmm6

	addq $16, %r8
	addq $16, %r11
	subq $2, %r10k
	jmp .Lkloop

.Lkloop_odd:
	# Odd: do single
	movsd (%r8), %xmm0
	movsd (%r11), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm6

	addq $8, %r8
	addq $8, %r11
	subq $1, %r10k
	jmp .Lkloop

.Lkdone:
	# Horizontal sum
	movhpd %xmm6, %xmm7
	addpd %xmm7, %xmm6	# xmm6 = [sum, sum]

	# Load C[i][j] - need to recompute address since r11 was overwritten
	# C[i][j] = C + (i*n + j)*8
	# We have r10 = j, rbx = i, r12 = n
	movq %rbx, %r9
	imulq %r12, %r9		# i*n
	addq %r10, %r9		# i*n + j
	shlq $3, %r9		# (i*n + j)*8
	addq %rbp, %r9		# C[i][j]

	movsd (%r9), %xmm0		# C[i][j]

	mulsd %xmm4, %xmm6		# alpha * dot
	mulsd %xmm5, %xmm0		# beta * C
	addsd %xmm0, %xmm6		# result

	movsd %xmm6, (%r9)		# store back

	addq $1, %r10		# j++
	jmp .Linner

.Linner_end:
	addq $1, %rbx		# i++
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
