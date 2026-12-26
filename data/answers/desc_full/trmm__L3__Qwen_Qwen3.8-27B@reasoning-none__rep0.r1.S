	.section .text
	.globl trmm
	.type trmm, @function
	.p2align 4

trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V AMD64 ABI:
	#   %rdi  = m
	#   %rsi  = n
	#   %xmm0 = alpha
	#   %rdx  = A
	#   %rcx  = B
	#
	# Compute: B = alpha * A^T * B
	# A is m x m unit lower triangular (row-major).
	# B is m x n (row-major).
	#
	# For each (i,j):
	#   C(i,j) = sum_{k=i}^{m-1} A(k,i) * B(k,j)
	#   B(i,j) = alpha * C(i,j)
	#
	# A(k,i) for k > i is stored at A[k*m + i]. The diagonal element A(i,i) is 1.

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Assign:
	# %rbx = m
	# %r12 = n
	# %r13 = A
	# %r14 = B
	# %xmm6 = alpha (save from %xmm0)

	movq  %rdi, %rbx
	movq  %rsi, %r12
	movq  %rdx, %r13
	movq  %rcx, %r14
	movapd %xmm0, %xmm6   # alpha

	# i = 0
	movq  $0, %r15

.outer_i:
	cmpq  %rbx, %r15
	jge   .finish

	# For this i, we will compute B[i][j] for all j.
	# B[i][j] = alpha * (B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j))
	# Let's rename: original_B(i,j) = B[i*n + j]
	# result = alpha * (orig_B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * orig_B(k,j))
	#
	# But wait: B is overwritten. We're computing in-place.
	# B(i,j) gets overwritten. But when computing B(i',j') for i' > i,
	# we still need the ORIGINAL B(i,j) values for the dot product.
	# Since we process i from 0 to m-1, and for each i we use B(k,j) for k >= i,
	# when we're at row i, rows i, i+1, ..., m-1 still have their original values
	# (rows 0..i-1 have been overwritten, but we don't use them).
	# Wait: for B(i,j), we use B(k,j) for k from i to m-1.
	# Row i hasn't been overwritten yet (we're computing it now).
	# Rows i+1 to m-1 also haven't been overwritten yet.
	# So all the B(k,j) values we need are still the original ones.
	# Good, in-place is fine as long as we process i in increasing order.
	#
	# So: for each i:
	#   for each j:
	#     sum = B(i*n + j)  [the k=i term, A(i,i)=1]
	#     for k = i+1 to m-1:
	#       sum += A(k*m + i) * B(k*n + j)
	#     B(i*n + j) = alpha * sum

	# j = 0
	movq  $0, %r10

.outer_j:
	cmpq  %r12, %r10
	jge   .next_i

	# sum = B(i*n + j)
	movq  %r15, %rax
	imulq %r12, %rax        # rax = i * n
	addq  %r10, %rax        # rax = i*n + j
	movsd (%r14,%rax,8), %xmm0   # xmm0 = sum = B(i,j)

	# k = i + 1
	leaq  1(%r15), %r11

.inner_k:
	cmpq  %rbx, %r11
	jge   .scale_write

	# a = A[k*m + i]
	movq  %r11, %rax
	imulq %rbx, %rax        # rax = k * m
	addq  %r15, %rax        # rax = k*m + i
	movsd (%r13,%rax,8), %xmm1   # xmm1 = A(k,i)

	# b = B[k*n + j]
	movq  %r11, %rax
	imulq %r12, %rax        # rax = k * n
	addq  %r10, %rax        # rax = k*n + j
	movsd (%r14,%rax,8), %xmm2   # xmm2 = B(k,j)

	# sum += a * b
	vmulsd %xmm1, %xmm2, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0

	# k++
	incq  %r11
	jmp   .inner_k

.scale_write:
	# sum is in %xmm0, scale by alpha
	vmulsd %xmm6, %xmm0, %xmm0

	# Write B[i*n + j] = sum
	movq  %r15, %rax
	imulq %r12, %rax        # rax = i * n
	addq  %r10, %rax        # rax = i*n + j
	movsd %xmm0, (%r14,%rax,8)

	# j++
	incq  %r10
	jmp   .outer_j

.next_i:
	# i++
	incq  %r15
	jmp   .outer_i

.finish:
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	ret

	.size trmm, .-trmm
	.section .note.GNU-stack, "", @progbits
