	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = B
	# xmm0 = alpha

	pushq %rbx
	pushq %r12

	movq %rdi, %r11  # r11 = m (for comparison)
	movq %rsi, %r12  # r12 = n (for comparison)
	movsd %xmm0, %xmm0  # no-op, alpha is already in xmm0

	# We'll use r13 as the row index i
	movq $0, %r13  # i = 0

.Lrow_loop:
	cmpq %r11, %r13  # if i >= m, done
	jge .Ldone

	# r8 = pointer to row i of B: B + 8*n*i
	movq %r13, %rax
	mulq %rsi
	shlq $3, %rax
	addq %rcx, %r8  # r8 = &B[i][0]

	# Initialize the accumulation: we need to compute
	# sum over k from i+1 to m-1 of A[k][i] * B[k][j]
	# and then B[i][j] = alpha * (B[i][j] + sum)
	#
	# Let's first compute the dot product contribution from lower rows.
	# We'll accumulate into ymm registers.

	# Set up k loop: k from i+1 to m-1
	movq %r13, %r11
	addq $1, %r11  # k = i + 1

	# We need to accumulate: for each j, acc[j] = sum_k A[k][i] * B[k][j]
	# We'll use scalar for now, or vectorized.
	
	# Let's use AVX256 for the accumulation over k, but we need to be careful.
	# For each k, we load A[k][i] (a scalar) and multiply by B[k][0..3] etc.
	
	# Actually, let's think about this differently.
	# For a fixed i, we want to compute for all j:
	#   S[j] = sum_{k=i+1}^{m-1} A[k*m+i] * B[k*n+j]
	# then B[i*n+j] = alpha * (B[i*n+j] + S[j])
	
	# We can accumulate S in vector registers. Let's use two ymm registers
	# to hold partial sums (since we don't have a horizontal sum for this pattern).
	
	# Actually, for each j independently, S[j] is a scalar accumulation.
	# We can vectorize over j: for a block of 4 j's, we compute 4 partial sums.
	
	# Let's use:
	# ymm0 = alpha (we need to preserve it, or reload)
	# We'll use ymm1, ymm2 for accumulation of S for the current vector of 4 columns.
	
	# Hmm, this is getting complex. Let me re-think.
	
	# Simpler approach: for each i, for each k > i, update B[i][j] += A[k][i] * B[k][j] for all j.
	# Then at the end, multiply B[i][*] by alpha.
	
	# This is more natural. Let's do that.
	
	# For fixed i:
	#   For k from i+1 to m-1:
	#       a = A[k*m + i]
	#       For each j: B[i*n+j] += a * B[k*n+j]
	#   Then: For each j: B[i*n+j] *= alpha
	
	# Let's restructure.
	
	# Reload alpha into a register we'll keep.
	movsd %xmm0, %xmm1  # xmm1 = alpha (we'll use this later)
	
	# k loop for row i
	movq %r13, %r11
	addq $1, %r11  # k = i + 1
	
	# We'll iterate k from i+1 to m-1
.Lk_loop:
	cmpq %r11, %rdi  # if k >= m, done with k loop
	jge .Lk_done
	
	# r10 = pointer to row k of B: B + 8*n*k
	movq %r11, %rax
	mulq %rsi
	shlq $3, %rax
	addq %rcx, %r10  # r10 = &B[k][0]
	
	# rax = pointer to A[k*m + i]: A + 8*(k*m + i)
	movq %r11, %rax
	mulq %rdi
	addq %r13
	shlq $3, %rax
	addq %rdx, %rax  # rax = &A[k][i]
	
	# Load A[k][i] into a scalar, then broadcast to vector
	movsd (%rax), %xmm2  # xmm2 = A[k][i]
	vbroadcastsd %xmm2, %ymm2  # ymm2 = broadcast of A[k][i]
	
	# Now for each j: B[i*n+j] += ymm2 * B[k*n+j]
	# We process 4 doubles at a time.
	
	movq $0, %rbx  # j = 0
	movq %r12, %r14  # r14 = n (save)
	
.Lj_vec:
	cmpq $4, %rbx  # if j >= n-3, break to scalar
	movq %r12, %r15
	subq $4, %r15
	cmpl $0, %r15
	jle .Lj_scalar
	
	# Load 4 doubles from B[k][j..j+3]
	# r10 + 8*rbx
	movq %rbx, %rax
	shlq $3, %rax
	addq %r10, %rax
	vmovupd (%rax), %ymm3  # ymm3 = B[k][j..j+3]
	
	# Multiply by A[k][i] (broadcast in ymm2)
	vmulpd %ymm2, %ymm3, %ymm3  # ymm3 = A[k][i] * B[k][j..j+3]
	
	# Add to B[i][j..j+3]
	# r8 + 8*rbx
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	vmovupd (%rax), %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%rax)
	
	addq $4, %rbx
	jmp .Lj_vec
	
.Lj_scalar:
	cmpq %r12, %rbx
	jge .Lk_next_k
	
	# Scalar: B[i*n+rbx] += A[k][i] * B[k*n+rbx]
	movq %rbx, %rax
	shlq $3, %rax
	addq %r10, %rax
	movsd (%rax), %xmm3  # xmm3 = B[k][rbx]
	
	vmulsd %xmm2, %xmm3, %xmm3  # xmm3 = A[k][i] * B[k][rbx]
	
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	movsd (%rax), %xmm4
	addsd %xmm3, %xmm4
	movsd %xmm4, (%rax)
	
	addq $1, %rbx
	jmp .Lj_scalar
	
.Lk_next_k:
	addq $1, %r11
	jmp .Lk_loop
	
.Lk_done:
	# Now multiply B[i][j] by alpha for all j
	# ymm1 should still have alpha... let's check. We used xmm1 but haven't touched ymm1.
	# Actually, we used xmm1 to hold alpha. Let's reload into ymm.
	
	movsd %xmm1, %xmm5
	vbroadcastsd %xmm5, %ymm5  # ymm5 = broadcast of alpha
	
	movq $0, %rbx
.Lscale_vec:
	movq %r12, %r15
	subq $4, %r15
	cmpl $0, %r15
	jle .Lscale_scalar
	cmpq $4, %rbx
	jge .Lscale_scalar
	
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	vmovupd (%rax), %ymm3
	vmulpd %ymm5, %ymm3, %ymm3
	vmovupd %ymm3, (%rax)
	
	addq $4, %rbx
	jmp .Lscale_vec
	
.Lscale_scalar:
	cmpq %r12, %rbx
	jge .Lrow_next_i
	
	movq %rbx, %rax
	shlq $3, %rax
	addq %r8, %rax
	movsd (%rax), %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	movsd %xmm3, (%rax)
	
	addq $1, %rbx
	jmp .Lscale_scalar
	
.Lrow_next_i:
	addq $1, %r13
	jmp .Lrow_loop

.Ldone:
	popl %r12
	popl %rbx
	ret

	.size trmm, .-trmm
