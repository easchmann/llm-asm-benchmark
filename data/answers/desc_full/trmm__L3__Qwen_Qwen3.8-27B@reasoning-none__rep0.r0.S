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
	# C(i,j) = sum_{k=i}^{m-1} A(k,i) * B(k,j)
	# B(i,j) = alpha * C(i,j)
	#
	# Process i from 0 to m-1. For each i, accumulate sum over k,
	# then scale by alpha and write back.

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

	# Initialize sum vector to zero.
	# We'll use four YMM registers to hold up to 16 doubles of sum.
	# But n can be any size, so we'll iterate j in chunks.
	# Actually, for simplicity and correctness, let's do a scalar j-loop
	# that accumulates into a temporary array on the stack, or just
	# use registers for small n and memory for larger.
	#
	# Simplest correct approach: for each i, for each j, compute the
	# full dot product in scalar fashion.
	
	# j = 0
	movq  $0, %r10

.outer_j:
	cmpq  %r12, %r10
	jge   .next_i

	# sum = 0.0
	vxorpd %xmm0, %xmm0, %xmm0   # sum in %xmm0

	# k = i
	movq  %r15, %r11

.inner_k:
	cmpq  %rbx, %r11
	jge   .scale_write

	# a = A[k*m + i]
	# element index = k*m + i
	movq  %r11, %rax
	imulq %rbx, %rax        # rax = k * m
	addq  %r15, %rax        # rax = k*m + i
	movsd (%r13,%rax,8), %xmm1   # xmm1 = A(k,i)

	# b = B[k*n + j]
	# element index = k*n + j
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
	# element index = i*n + j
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
