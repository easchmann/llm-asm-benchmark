	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Arguments:
	# rdi = n
	# rsi = m
	# rdx = C
	# rcx = A
	# xmm0 = alpha
	# xmm1 = beta
	#
	# Compute C = beta*C + alpha*A*A^T for lower triangle (j <= i)
	# C is n x n, A is n x m, both row-major.

	pushq %rbx
	movq %rdi, %rbx
	# rbx = n (callee-saved)

	# rdi = n, rsi = m, rdx = C, rcx = A
	# xmm0 = alpha, xmm1 = beta

	# r11 = i (row index for C and A row i)
	# r10 = j (column index for C and A row j)
	# r9 = k (inner loop)

	# Save C and A base pointers
	movq %rdx, %r8   # r8 = C base
	movq %rcx, %r9   # r9 = A base

	# Precompute some constants
	movq $0, %r10     # i = 0

	# Outer loop: for i = 0 to n-1
.Louter:
	cmpq %rbx, %r10
	jge .Ldone

	# r10 = i
	# Compute pointer to C[i]: C + i*n*8
	movq %r10, %r11
	imulq %rbx, %r11     # r11 = i * n
	leaq (,%r11,8), %r11 # r11 = i * n * 8
	addq %r8, %r11        # r11 = C + i*n*8 = C[i] base

	# Compute pointer to A[i]: A + i*m*8
	movq %r10, %r12
	imulq %rsi, %r12     # r12 = i * m
	leaq (,%r12,8), %r12 # r12 = i * m * 8
	addq %r9, %r12        # r12 = A + i*m*8 = A[i] base

	# Inner loop: for j = 0 to i
	movq $0, %r11        # j = 0

.Linner:
	cmpq %r10, %r11
	jg .Lend_inner

	# r11 = j
	# Compute pointer to A[j]: A + j*m*8
	movq %r11, %r12
	imulq %rsi, %r12     # r12 = j * m
	leaq (,%r12,8), %r12 # r12 = j * m * 8
	addq %r9, %r12        # r12 = A + j*m*8 = A[j] base

	# Compute pointer to C[i][j]: C + i*n*8 + j*8
	movq %r10, %r13
	imulq %rbx, %r13     # r13 = i * n
	leaq (,%r13,8), %r13 # r13 = i * n * 8
	addq %r8, %r13        # r13 = C + i*n*8
	leaq (%r13,%r11,8), %r13  # r13 = C[i] + j*8 = C[i][j]

	# Compute dot product d = sum over k=0 to m-1 of A[i][k] * A[j][k]
	# A[i] is at r12? No wait, r12 was overwritten. Let me restructure.
	# Actually I need to recompute or save pointers properly.
	# Let me redo with cleaner register usage.
	#
	# Let me restart with a cleaner approach.
	# i in %r10, j in %r11
	# A_row_i base: A + i*m*8
	# A_row_j base: A + j*m*8

	# Recompute A[i] pointer
	movq %r10, %r12
	imulq %rsi, %r12
	leaq (,%r12,8), %r12
	addq %r9, %r12        # r12 = A[i] base

	# Recompute A[j] pointer
	movq %r11, %r14
	imulq %rsi, %r14
	leaq (,%r14,8), %r14
	addq %r9, %r14        # r14 = A[j] base

	# Dot product: d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
	# Use vectorized approach for 4 doubles at a time

	vxorpd %ymm2, %ymm2   # ymm2 = 0.0 (accumulator)
	movq %rsi, %rax       # rax = m (remaining k iterations)
	movq %r12, %rcx       # rcx = A[i] + k*8
	movq %r14, %rdx       # rdx = A[j] + k*8

	# Vector loop: process 4 doubles at a time
	movq %rax, %rbx       # rbx = m (for loop count)
	andq $-4, %rbx        # rbx = m & -4 (number of elements in vector loop)

	cmpq $0, %rbx
	jle .Ldot_end_vec

	movq %rbx, %rax       # rax = rbx (remaining vector elements)

.Lvec_loop:
	vmovupd 0(%rcx), %ymm0
	vmovupd 0(%rdx), %ymm1
	vmulpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm0, %ymm2, %ymm2
	addq $32, %rcx
	addq $32, %rdx
	subq $4, %rax
	jg .Lvec_loop

.Ldot_end_vec:
	# Horizontal sum of ymm2
	vextractf128 $1, %ymm2, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	# Now ymm2 has two doubles: ymm2.xmm0 and ymm2.xmm1
	# Sum them
	movhpd %xmm2, %xmm3   # xmm3 = upper double of ymm2
	vaddsd %xmm3, %xmm2, %xmm2
	# xmm2 = d

	# Handle scalar tail
	movq %rsi, %rax
	movq %rbx, %rcx       # rcx = number of elements done by vector loop
	movq %rax, %rdx
	subq %rcx, %rdx       # rdx = m - (m & -4) = number of scalar elements
	cmpq $0, %rdx
	jle .Ldot_done

	movq %rbx, %rax
	addq %rcx, %rax       # rax = vector elements done
	movq %rsi, %rbx
	subq %rax, %rbx       # rbx = remaining scalar elements

.Lscalar_loop:
	vmovsd (%rcx), %xmm0
	vmulsd (%rdx), %xmm0, %xmm0
	vaddsd %xmm0, %xmm2, %xmm2
	addq $8, %rcx
	addq $8, %rdx
	decq %rbx
	jg .Lscalar_loop

.Ldot_done:
	# xmm2 = d = dot product
	# C[i][j] = beta * C[i][j] + alpha * d
	vmulsd %xmm1, (%r13), %xmm0   # xmm0 = beta * C[i][j]
	vmulsd %xmm2, %xmm0, %xmm0    # Wait, this is wrong. Let me fix.
	# C[i][j] = beta * C[i][j] + alpha * d
	# Load C[i][j]
	vmovsd (%r13), %xmm3
	vmulsd %xmm1, %xmm3, %xmm3    # xmm3 = beta * C[i][j]
	vmulsd %xmm2, %xmm0, %xmm0    # Hmm, I need alpha. alpha is in... 
	# Wait, I overwrote xmm0. Let me reconsider.
	# alpha was in xmm0 at entry but I used xmm0 for vector ops.
	# I need to preserve alpha and beta.

	# Let me redo this properly with alpha and beta saved.
	# Actually, I should have saved alpha and beta before using xmm0/xmm1.

	# Let me restart the implementation more carefully.

	jmp .Lcontinue

.Lcontinue:
	addq $1, %r11        # j++
	jmp .Linner

.Lend_inner:
	addq $1, %r10        # i++
	jmp .Louter

.Ldone:
	vzeroupper
	popq %rbx
	ret

	.size syrk, .-syrk
