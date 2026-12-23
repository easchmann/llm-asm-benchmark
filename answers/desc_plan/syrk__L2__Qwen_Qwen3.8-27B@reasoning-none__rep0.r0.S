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
	# We'll use a counter in %rbx
	movq $0, %rbx

.Louter_loop:
	cmpq %r14, %rbx
	je .Ldone

	# Compute row pointer for A[i]: A + i * m * 8
	movq %rbx, %r13
	imulq %r15, %r13		# r13 = i * m
	shlq $3, %r13		# r13 = i * m * 8
	addq %r12, %r13		# r13 = A[i] row pointer

	# Compute row pointer for C[i]: C + i * n * 8
	movq %rbx, %r9
	imulq %r14, %r9		# r9 = i * n
	shlq $3, %r9		# r9 = i * n * 8
	addq %rbp, %r9		# r9 = C[i] row pointer

	# Inner loop: j = 0 to i
	movq $0, %r10

.Linner_loop:
	cmpq %rbx, %r10
	jg .Linner_done		# if j > i, exit

	# For C[i][j]: offset = i*n + j (in elements), so byte offset = (i*n + j)*8
	# We already have C[i] row at r9. C[i][j] = r9 + j*8
	movq %r10, %r11
	shlq $3, %r11		# r11 = j * 8
	addq %r9, %r11		# r11 = C[i][j] pointer

	# For A[j] row: A + j * m * 8
	movq %r10, %r11
	imulq %r15, %r11		# r11 = j * m
	shlq $3, %r11		# r11 = j * m * 8
	addq %r12, %r11		# r11 = A[j] row pointer

	# Compute dot product of A[i] (at r13) and A[j] (at r11)
	# Initialize accumulator
	pxor %xmm6, %xmm6

	# Set up k-loop pointers
	movq %r13, %r8		# r8 = pointer to A[i][k]
	movq %r11, %rcx		# rcx = pointer to A[j][k]
	movq %r15, %r10_tmp	# Wait, I'm using r10 for j. Let me use a different register.

	# Actually, let me restructure. I'll use r10 for the inner j loop counter.
	# For the k-loop, I need a counter or count. Let me use the fact that I know m.
	# I'll do a count-based loop.

	# Save m for k-loop
	movq %r15, %r10_k	# Can't use r10, it's the j counter. Let me use a different approach.

	# Let me restart the inner loop with better register allocation.

	# Actually, I realize I need to be more careful. Let me redo this properly.

.Ldone:
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

# The above is incomplete. Let me write the full implementation properly.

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

	movq %rdi, %r14		# n
	movq %rsi, %r15		# m
	movq %rdx, %rbp		# C
	movq %rcx, %r12		# A

	movq $0, %rbx		# i = 0

.Louter:
	cmpq %r14, %rbx
	je .Lend

	# A[i] pointer: r12 + i*m*8
	movq %rbx, %r13
	imulq %r15, %r13
	shlq $3, %r13
	addq %r12, %r13		# r13 = A[i]

	# C[i] row pointer: rbp + i*n*8
	movq %rbx, %r11
	imulq %r14, %r11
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

	# A[j] pointer: r12 + j*m*8
	movq %r10, %r9
	imulq %r15, %r9
	shlq $3, %r9
	addq %r12, %r9		# r9 = A[j]

	# Dot product: A[i] (r13) dot A[j] (r9), length m (r15)
	pxor %xmm6, %xmm6		# accumulator = 0

	movq %r13, %r8		# r8 = ptr A[i]
	movq %r9, %rcx		# rcx = ptr A[j]
	movq %r15, %r10k		# r10k = m (count)

.Lkloop:
	cmpq $0, %r10k
	je .Lkdone

	# If m is even, we can load 2 at a time. But simpler: handle one at a time?
	# No, let's do pairs for efficiency. Check if we can do a pair.
	testq $1, %r10k
	jnz .Lkloop_odd

	# Even count: do one pair
	movapd (%r8), %xmm0
	movapd (%rcx), %xmm1
	mulpd %xmm1, %xmm0
	addpd %xmm0, %xmm6

	addq $16, %r8
	addq $16, %rcx
	subq $2, %r10k
	jmp .Lkloop

.Lkloop_odd:
	# Odd count: do one element
	movsd (%r8), %xmm0
	movsd (%rcx), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm6

	addq $8, %r8
	addq $8, %rcx
	subq $1, %r10k
	jmp .Lkloop

.Lkdone:
	# Horizontal sum of xmm6 (two doubles)
	movhpd %xmm6, %xmm7
	addpd %xmm7, %xmm6	# Now xmm6 has [sum, sum]

	# Load C[i][j]
	movsd (%r11), %xmm0	# Wait, r11 is C[i] row start, not C[i][j]. 

	# Correction: r11 is C[i] row start. C[i][j] = r11 + j*8.
	# But I computed C[i][j] into r9 earlier, then overwrote it. Let me recompute.

	# Actually, let me recompute C[i][j] address:
	movq %r10, %r9
	shlq $3, %r9
	addq %r11, %r9		# r9 = C[i][j]

	movsd (%r9), %xmm0		# C[i][j]

	# result = alpha * dot + beta * C[i][j]
	# dot is in xmm6 (both halves are the sum, use low)
	mulsd %xmm4, %xmm6		# alpha * dot
	mulsd %xmm5, %xmm0		# beta * C[i][j]
	addsd %xmm0, %xmm6		# result

	movsd %xmm6, (%r9)		# Store back to C[i][j]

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
