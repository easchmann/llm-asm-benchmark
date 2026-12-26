	.text
	.globl trmm
	.type trmm, @function

trmm:
	# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
	pushq	%rbx
	pushq	%r12

	# r12 = n & -4 (number of vector columns)
	movq	%rsi, %r12
	andq	$-4, %r12
	movq	%r12, %rbx	# rbx will be the j index for scalar tail; but actually rbx = n (for scalar comparison)? Let me reconsider.
	# Actually, let me re-think register usage.
	# Let me use:
	# rbx = n (for scalar loop bound)
	# r12 = n & -4 (vector part count)

	movq	%rsi, %rbx	# rbx = n

	# Broadcast alpha to ymm0
	vbroadcastsd	%xmm0, %ymm0

	# Outer loop: i from 0 to m-1
	# r9 = i
	movq	$0, %r9
	cmpq	%rdi, %r9
	jge	.Ldone

.Louter:
	# For row i, we need to compute:
	# temp = B[i][j] + sum_{k=i+1}^{m-1} A[k*m + i] * B[k*n + j]
	# B[i][j] = alpha * temp

	# r8 = pointer to B row i: B + 8*n*i
	leaq	(%rcx, %r9, 8), %rax  # temporary, we need 8*n*i
	# Actually: B + 8*n*i. n is in rsi.
	# Let me compute: row_ptr = B + 8*n*i
	# 8*n*i = (8*n) * i. Let's compute 8*n first.
	movq	%rsi, %rax
	shlq	$3, %rax	# rax = 8*n
	imulq	%r9, %rax	# rax = 8*n*i
	addq	%rcx, %r8	# r8 = B + 8*n*i

	# Initialize temp to B row i (we'll accumulate)
	# We need to load B[i][j] for all j and add A[k*m+i]*B[k][j] for k > i
	# Then multiply by alpha.

	# First, load B row i into ymm registers (vector part)
	# Vector part: j from 0 to r12-1, step 4
	# We'll use a temporary approach: load B[i][j], then for each k, add A[k][i]*B[k][j]

	# Let me restructure: for each i:
	#   # Load B row i into ymm temp registers
	#   # For k from i+1 to m-1:
	#   #   broadcast A[k][i], multiply by B[k][j] (vector), add to temp
	#   # Multiply temp by alpha, store to B row i
	#   # Also handle scalar tail

	# Vector part: process 4 doubles at a time
	# r10 = k index
	# rax = pointer to A[k*m + i], advances by 8*m per k
	# r10 = pointer to B row k: B + 8*n*k

	# Load B row i (vector part) into ymm3
	vmovupd	(%r8), %ymm3	# j=0..3
	vmovupd	32(%r8), %ymm4	# j=4..7
	# Wait, r12 might be 4, 8, 12, etc. We need to handle all j < r12.
	# Since r12 is a multiple of 4, and we process 4 at a time, we need r12/4 vectors.
	# But r12 could be up to n which is arbitrary. We can't unroll all.
	# Let me use a loop for the vector part too.

	# Actually, let me think differently. For each i:
	#   We need to accumulate: sum = B_row_i + sum_{k>i} A[k,i] * B_row_k
	#   Then B_row_i = alpha * sum

	# Let me use ymm3 as accumulator for the vector part.
	# But we have multiple j positions (r12/4 of them). We need to process each.

	# Hmm, this is getting complex. Let me restructure:
	# For each i:
	#   For each j group (vector):
	#     Load B[i][j:j+4] into ymm
	#     For k from i+1 to m-1:
	#       Load A[k][i], broadcast
	#       Load B[k][j:j+4]
	#       Multiply, add
	#     Multiply by alpha, store
	#   For scalar tail: similar

	# But this means we re-loop over k for each j group, which is inefficient.
	# Better: for each i, for each k > i, update all j at once.

	# Let me use:
	# For each i:
	#   # Load B row i (all j) into registers... but we can't hold all in registers if n is large.
	#   # So we must stream.

	# Approach: For each i:
	#   # First, for the vector part (j from 0 to r12-1, step 4):
	#     # Load B[i][j] into ymm3
	#     # For k from i+1 to m-1:
	#     #   broadcast A[k*m+i] into ymm2
	#     #   load B[k*n + j] into ymm5
	#     #   ymm3 += ymm2 * ymm5
	#     # ymm3 *= alpha
	#     # store ymm3 to B[i][j]
	#   # Then scalar tail (j from r12 to n-1):
	#     # Similar but with scalar doubles

	# This is O(m * n / 4) vector ops plus O(m^2 * n) which matches the algorithm.

	# Let me implement this.

	# For the current i, process vector part
	movq	$0, %rbx	# rbx = j offset for vector part
	cmpq	%r12, %rbx
	je	.Lscalar_part

.Lvec_j:
	# j is in rbx, process 4 doubles starting at B[i][rbx]
	# Load B[i][rbx .. rbx+3]
	leaq	(%r8, %rbx, 8), %rax	# rax = &B[i][rbx]
	vmovupd	(%rax), %ymm3

	# For k from i+1 to m-1
	movq	%r9, %r11
	addq	$1, %r11
	cmpq	%rdi, %r11
	je	.Lscale_vec	# if k == m, skip k loop

.Lk_loop_vec:
	# r11 = k
	# Compute A[k*m + i] address: A + 8*(k*m + i)
	# k*m + i = k*m + i. Let's compute 8*(k*m + i) = 8*k*m + 8*i
	# rax = A + 8*(k*m + i)
	movq	%rdi, %rax	# m
	imulq	%r11, %rax	# rax = k*m
	addq	%r9, %rax	# rax = k*m + i
	shlq	$3, %rax	# rax = 8*(k*m + i)
	addq	%rdx, %rax	# rax = &A[k*m + i]

	# Load A[k][i] and broadcast to ymm2
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Load B[k*n + j] where j = rbx
	# B row k starts at B + 8*n*k
	# Element j is at offset 8*j from row start
	movq	%rsi, %rax	# n
	shlq	$3, %rax	# 8*n
	imulq	%r11, %rax	# 8*n*k
	addq	%rcx, %rax	# B row k start
	leaq	(%rax, %rbx, 8), %rax	# &B[k][rbx]
	vmovupd	(%rax), %ymm5

	# ymm3 += ymm2 * ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	# Next k
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lk_loop_vec

.Lscale_vec:
	# Multiply by alpha
	vmulpd	%ymm0, %ymm3, %ymm3

	# Store back to B[i][rbx]
	leaq	(%r8, %rbx, 8), %rax
	vmovupd	%ymm3, (%rax)

	# Next j group
	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lvec_j

.Lscalar_part:
	# Process scalar tail: j from r12 to n-1
	cmpq	%r12, %rbx
	movq	%r12, %rbx	# rbx = j
	cmpq	%rsi, %rbx
	je	.Lnext_i

.Lscalar_j:
	# j is in rbx
	# Load B[i][j]
	leaq	(%r8, %rbx, 8), %rax
	vmovsd	(%rax), %xmm3

	# For k from i+1 to m-1
	movq	%r9, %r11
	addq	$1, %r11
	cmpq	%rdi, %r11
	je	.Lscale_scalar

.Lk_loop_scalar:
	# Compute A[k*m + i]
	movq	%rdi, %rax
	imulq	%r11, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	vmovsd	(%rax), %xmm2

	# Load B[k*n + j]
	movq	%rsi, %rax
	shlq	$3, %rax
	imulq	%r11, %rax
	addq	%rcx, %rax
	leaq	(%rax, %rbx, 8), %rax
	vmovsd	(%rax), %xmm5

	# xmm3 += xmm2 * xmm5
	vmulpd	%xmm2, %xmm5, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3

	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lk_loop_scalar

.Lscale_scalar:
	vmulpd	%xmm0, %xmm3, %xmm3
	leaq	(%r8, %rbx, 8), %rax
	vmovupd	%xmm3, (%rax)

	addq	$1, %rbx
	cmpq	%rsi, %rbx
	jb	.Lscalar_j

.Lnext_i:
	# Next i
	addq	$1, %r9
	cmpq	%rdi, %r9
	jb	.Louter

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
