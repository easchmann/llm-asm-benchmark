	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	# Load arguments 9-12 from stack
	# At entry: rsp points to return address
	# [rbp+8] = arg 9 (w)
	# [rbp+16] = arg 10 (x)
	# [rbp+24] = arg 11 (y)
	# [rbp+32] = arg 12 (z)
	movq	8(%rbp), %r12
	movq	16(%rbp), %r13
	movq	24(%rbp), %r14
	movq	32(%rbp), %r15

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Align stack to 16 bytes for AVX (optional but good practice)
	# We allocated 64 bytes for gather indices buffer in plan, but here we use scalar for phase 2
	# Let's just ensure 16-byte alignment for local vars if any.
	# Currently no local vars other than registers.
	# subq $0, %rsp

	# Save alpha and beta to memory since xmm0/xmm1 might be clobbered
	# Or we can just reload them from the stack? 
	# The stack values for alpha/beta are not in our new frame easily.
	# alpha was in xmm0, beta in xmm1.
	# Let's save them to the stack.
	# Current RSP is after pushes. 
	# Save alpha at -16(%rsp), beta at -8(%rsp)? 
	# Let's allocate a small stack frame.
	subq	$16, %rsp
	movsd	%xmm0, -16(%rsp)
	movsd	%xmm1, -8(%rsp)

	# n is in %rdi
	# A is in %rcx
	# u1 is in %r8
	# v1 is in %r9
	# u2 is in %r10
	# v2 is in %r11

	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %rax
.Lp1_i:
	cmpq	%rdi, %rax
	je	.Lp1_done
	# Load u1[i] and u2[i]
	movsd	(%r8,%rax,8), %xmm0
	movsd	(%r10,%rax,8), %xmm1
	
	# Pointers for row i of A
	movq	%rax, %r14
	imulq	%rdi, %r14
	lea	(%rcx,%r14,8), %r13		# r13 = &A[i][0]
	
	movq	$0, %rbx
.Lp1_j:
	cmpq	%rdi, %rbx
	je	.Lp1_j_done
	
	# Vectorized main body if possible? 
	# To keep it simple and correct without complex alignment checks, 
	# we can just do scalar loops. Given the overhead of setup, scalar is fine for small n.
	# But let's try a simple AVX loop for n>=8.
	
	# Check if we can do a vector step
	movq	%rbx, %r15
	addq	$8, %r15
	cmpq	%rdi, %r15
	jge	.Lp1_scalar_tail
	
	# Load 8 doubles from v1, v2, A
	# v1[rbx...rbx+7], v2[rbx...rbx+7], A[i][rbx...rbx+7]
	# r13 is A row pointer. We need to advance r13 by rbx*8 first? 
	# Or calculate address: r13 + rbx*8
	lea	(%r13,%rbx,8), %r15		# r15 = &A[i][rbx]
	
	vmovupd	(%r9,%rbx,8), %ymm2		# v1
	vmovupd	(%r11,%rbx,8), %ymm3	# v2
	vmovupd	(%r15), %ymm4			# A row segment
	
	# Broadcast u1[i] and u2[i]
	vbroadcastsd	%xmm0, %ymm5		# u1
	vbroadcastsd	%xmm1, %ymm6		# u2
	
	# Compute: A += u1*v1 + u2*v2
	vmulpd	%ymm5, %ymm2, %ymm7		# u1 * v1
	vmulpd	%ymm6, %ymm3, %ymm8		# u2 * v2
	vaddpd	%ymm8, %ymm7, %ymm9		# sum of products
	vaddpd	%ymm9, %ymm4, %ymm10		# A + sum
	vmovupd	%ymm10, (%r15)			# Store back
	
	addq	$8, %rbx
	jmp	.Lp1_j

.Lp1_scalar_tail:
	# Scalar loop for remaining elements
	# Current index in rbx
	movsd	(%r13,%rbx,8), %xmm2
	movsd	(%r9,%rbx,8), %xmm3
	movsd	(%r11,%rbx,8), %xmm4
	movsd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm5		# u1 * v1
	movsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6		# u2 * v2
	addsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm2
	movsd	%xmm2, (%r13,%rbx,8)
	
	addq	$1, %rbx
	jmp	.Lp1_j

.Lp1_j_done:
	addq	$1, %rax
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: x[i] += beta * sum_j(A[j][i] * y[j])
	# A is row-major. A[j][i] is at A + j*n + i.
	# This is a column access, strided by n.
	# We do this with a scalar loop for simplicity and correctness.
	# beta is at -8(%rsp)
	
	movq	$0, %rax
.Lp2_i:
	cmpq	%rdi, %rax
	je	.Lp2_done
	# rax = i
	vxorpd	%xmm0, %xmm0		# sum = 0
	movq	$0, %rbx
.Lp2_j:
	cmpq	%rdi, %rbx
	je	.Lp2_j_done
	# rbx = j
	# Load A[j][i]
	movq	%rbx, %r15
	imulq	%rdi, %r15
	addq	%rax, %r15
	movsd	(%rcx,%r15,8), %xmm1
	
	# Load y[j]
	movsd	(%r14,%rbx,8), %xmm2
	
	# sum += A[j][i] * y[j]
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	
	addq	$1, %rbx
	jmp	.Lp2_j
.Lp2_j_done:
	# sum is in xmm0
	# x[i] += beta * sum
	mulsd	-8(%rsp), %xmm0		# xmm0 = sum * beta
	
	# Load x[i], add, store
	movsd	(%r13,%rax,8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13,%rax,8)
	
	addq	$1, %rax
	jmp	.Lp2_i
.Lp2_done:

	# Phase 3: x[i] += z[i]
	# x is r13, z is r15
	movq	$0, %rax
.Lp3:
	cmpq	%rdi, %rax
	je	.Lp3_done
	# Vectorize
	movq	%rax, %r14
	addq	$8, %r14
	cmpq	%rdi, %r14
	jge	.Lp3_scalar
	
	vmovupd	(%r13,%rax,8), %ymm0
	vmovupd	(%r15,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	
	addq	$8, %rax
	jmp	.Lp3

.Lp3_scalar:
	movsd	(%r13,%rax,8), %xmm0
	movsd	(%r15,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lp3
.Lp3_done:

	# Phase 4: w[i] += alpha * sum_j(A[i][j] * x[j])
	# w is r12
	# alpha is at -16(%rsp)
	
	movq	$0, %rax
.Lp4_i:
	cmpq	%rdi, %rax
	je	.Lp4_done
	# rax = i
	vxorpd	%xmm0, %xmm0		# sum = 0
	movq	$0, %rbx
	
	# Row pointer for A
	movq	%rax, %r15
	imulq	%rdi, %r15
	lea	(%rcx,%r15,8), %r14	# r14 = &A[i][0]
	
.Lp4_j:
	cmpq	%rdi, %rbx
	je	.Lp4_j_done
	
	# Vectorize
	movq	%rbx, %r15
	addq	$8, %r15
	cmpq	%rdi, %r15
	jge	.Lp4_scalar
	
	# Load A[i][rbx...], x[rbx...]
	vmovupd	(%r14,%rbx,8), %ymm1
	vmovupd	(%r13,%rbx,8), %ymm2
	vfmadd231pd	%ymm1, %ymm2, %xmm0
	
	addq	$8, %rbx
	jmp	.Lp4_j

.Lp4_scalar:
	movsd	(%r14,%rbx,8), %xmm1
	movsd	(%r13,%rbx,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %rbx
	jmp	.Lp4_j
.Lp4_j_done:
	
	# w[i] += alpha * sum
	mulsd	-16(%rsp), %xmm0
	movsd	(%r12,%rax,8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12,%rax,8)
	
	addq	$1, %rax
	jmp	.Lp4_i
.Lp4_done:

	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
