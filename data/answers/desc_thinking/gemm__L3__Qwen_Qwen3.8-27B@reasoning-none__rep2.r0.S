	.file	"gemm.S"
	.text
	.globl	gemm
	.type	gemm, @function
	.p2align	4

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# 
# System V AMD64 ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8 = A
#   r9 = B
#
# Memory layout: row-major
#   A is ni x nk, B is nk x nj, C is ni x nj
#
# C = alpha * (A * B) + beta * C

gemm:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	# Save callee-saved XMM registers we might use
	pushq	%xmm6
	pushq	%xmm7
	pushq	%xmm8
	pushq	%xmm9
	pushq	%xmm10
	pushq	%xmm11
	pushq	%xmm12
	subq	$24, %rsp   # align to 16 bytes and some space

	# Move arguments to local registers for convenience
	# r12 = ni
	# r13 = nj
	# r14 = nk
	# xmm0 = alpha (keep)
	# xmm1 = beta (keep)
	# rcx = C
	# r8  = A
	# r9  = B

	movq	%rdi, %r12      # r12 = ni
	movq	%rsi, %r13      # r13 = nj
	movq	%rdx, %r14      # r14 = nk

	# If any dimension is 0, return early (but problem says >= 1, still safe)
	testq	%r12, %r12
	jle	.Ldone
	testq	%r13, %r13
	jle	.Ldone
	testq	%r14, %r14
	jle	.Ldone

	# We'll do a simple triple loop with SSE/AVX where possible.
	# For simplicity and correctness, we do element-wise with scalar
	# operations, but we can unroll the k-loop and use vector ops
	# for the inner j-loop if nj is large enough.
	
	# Actually, let's implement a reasonably efficient version:
	# Outer loops: i from 0 to ni-1, j from 0 to nj-1
	# Inner loop: k from 0 to nk-1, accumulate sum
	# C[i*nj + j] = alpha * sum + beta * C[i*nj + j]
	#
	# We'll process one row of A and one row of B at a time for a
	# given output element, but actually it's better to think of it as:
	# For each i, for each j, compute dot product of row i of A and col j of B.
	#
	# A better approach for performance: 
	# For each i, for each k, we can vectorize over j.
	# C[i][j] += A[i][k] * B[k][j] for all j.
	# This is more cache-friendly.
	
	# Let me implement the straightforward triple loop with the k-loop
	# vectorized over j using SSE.
	
	# Registers:
	# rax = i
	# rbx = j  
	# rcx = C
	# r8  = A
	# r9  = B
	# r10 = temp
	# r11 = temp
	# r12 = ni
	# r13 = nj
	# r14 = nk
	# xmm0 = alpha
	# xmm1 = beta
	# xmm2-xmm15 = available (xmm12-xmm15 are callee-saved, we saved xmm6-12)
	
	# Let's use xmm2 = accumulator (for current j)
	# But actually, let's do the j-vectorized approach:
	# For fixed i and k, multiply A[i][k] by B[k][0..nj-1] and add to C[i][0..nj-1].
	# Then scale by alpha at the end, or incorporate alpha.
	
	# Let me just do the simple scalar approach for correctness first,
	# then it can be optimized. Given the constraints, let's do a
	# reasonably efficient version.
	
	# Simple triple loop:
	# for i in 0..ni-1:
	#   for j in 0..nj-1:
	#     sum = 0
	#     for k in 0..nk-1:
	#       sum += A[i*nk+k] * B[k*nj+j]
	#     C[i*nj+j] = alpha*sum + beta*C[i*nj+j]
	
	# Let's implement this with SSE for the inner accumulation.
	
	movq	$0, %rax    # i = 0
.Lloop_i:
	# Compute base offsets
	# A_i_base = r8 + rax * nk * 8
	# C_i_base = rcx + rax * nj * 8
	
	# For each j:
	movq	$0, %rbx   # j = 0
.Lloop_j:
	# Accumulator
	movapd	%xmm0, %xmm2
	movapd	%xmm1, %xmm3
	# xmm2 = alpha, xmm3 = beta
	# We need sum = 0, then accumulate.
	# Actually, let me use xmm4 as accumulator.
	movapd	%xmm0, %xmm4   # not right, let me think again.
	
	# Let's do:
	# acc = 0
	# for k:
	#   acc += A[i*nk+k] * B[k*nj+j]
	# C[i*nj+j] = alpha*acc + beta*C[i*nj+j]
	
	movsd	$0, %xmm4     # accumulator = 0
	
	movq	$0, %r10    # k = 0
.Lloop_k:
	# Load A[i*nk + k]
	# offset = rax * nk * 8 + r10 * 8
	movq	%rax, %r11
	imulq	%r14, %r11    # r11 = i * nk
	addq	%r10, %r11    # r11 = i*nk + k
	shlq	$3, %r11      # r11 = (i*nk+k)*8
	movsd	(%r8,%r11), %xmm5   # A[i*nk+k]
	
	# Load B[k*nj + j]
	movq	%r10, %r11
	imulq	%r13, %r11    # r11 = k * nj
	addq	%rbx, %r11    # r11 = k*nj + j
	shlq	$3, %r11      # r11 = (k*nj+j)*8
	movsd	(%r9,%r11), %xmm6   # B[k*nj+j]
	
	# Accumulate
	mulsd	%xmm6, %xmm5   # xmm5 = A[i][k] * B[k][j]
	addsd	%xmm5, %xmm4   # acc += product
	
	# Next k
	addq	$1, %r10
	cmpq	%r14, %r10
	jl	.Lloop_k
	
	# Now compute C[i*nj+j] = alpha*acc + beta*C[i*nj+j]
	# Load current C[i*nj+j]
	movq	%rax, %r11
	imulq	%r13, %r11    # r11 = i * nj
	addq	%rbx, %r11    # r11 = i*nj + j
	shlq	$3, %r11      # r11 = (i*nj+j)*8
	movsd	(%rcx,%r11), %xmm5   # C[i*nj+j]
	
	# result = alpha * acc + beta * C[i*nj+j]
	mulsd	%xmm0, %xmm4   # alpha * acc
	mulsd	%xmm1, %xmm5   # beta * C[i*nj+j]
	addsd	%xmm5, %xmm4   # result
	
	# Store back
	movsd	%xmm4, (%rcx,%r11)
	
	# Next j
	addq	$1, %rbx
	cmpq	%r13, %rbx
	jl	.Lloop_j
	
	# Next i
	addq	$1, %rax
	cmpq	%r12, %rax
	jl	.Lloop_i

.Ldone:
	# Restore
	addq	$24, %rsp
	popq	%xmm12
	popq	%xmm11
	popq	%xmm10
	popq	%xmm9
	popq	%xmm8
	popq	%xmm7
	popq	%xmm6
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gemm, .-gemm
	.ident	"GCC: (GNU) 10.0"
	.section .note.GNU-stack,"",@progbits
