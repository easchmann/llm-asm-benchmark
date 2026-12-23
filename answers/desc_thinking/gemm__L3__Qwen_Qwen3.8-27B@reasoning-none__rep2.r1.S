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
#   r8  = A
#   r9  = B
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

	# Save callee-saved XMM registers we use (xmm6-xmm11)
	# We'll use xmm2-xmm5, but to be safe save xmm6-xmm11 if needed
	# Actually, let's save xmm6-xmm11 since we might use them
	# In System V, callee-saved XMM are xmm6-xmm15
	# We'll save xmm6 through xmm11 (the ones we might use)

	# Save xmm6-xmm11
	movdqa	%xmm6, -16(%rsp)
	movdqa	%xmm7, -32(%rsp)
	movdqa	%xmm8, -48(%rsp)
	movdqa	%xmm9, -64(%rsp)
	movdqa	%xmm10, -80(%rsp)
	movdqa	%xmm11, -96(%rsp)

	# Align stack to 16 bytes
	# After push of rbp, rbx, r12, r13, r14, r15: 6 * 8 = 48 bytes
	# Plus our 6 xmm saves (96 bytes) = 144 bytes, which is already 16-byte aligned
	# Actually let's be careful. Let's just not save extra if we don't need to.
	# Let's use only xmm2, xmm3, xmm4, xmm5, xmm6 - but we saved xmm6.
	# Let's simplify: save xmm6, xmm7, xmm8, xmm9, xmm10, xmm11

	# Move arguments to local registers
	movq	%rdi, %r12      # r12 = ni
	movq	%rsi, %r13      # r13 = nj
	movq	%rdx, %r14      # r14 = nk
	# xmm0 = alpha, xmm1 = beta (keep)
	# rcx = C, r8 = A, r9 = B

	# If any dimension is 0, return early
	testq	%r12, %r12
	jle	.Ldone
	testq	%r13, %r13
	jle	.Ldone
	testq	%r14, %r14
	jle	.Ldone

	# Triple loop:
	# for i in 0..ni-1:
	#   for j in 0..nj-1:
	#     sum = 0
	#     for k in 0..nk-1:
	#       sum += A[i*nk+k] * B[k*nj+j]
	#     C[i*nj+j] = alpha*sum + beta*C[i*nj+j]

	movq	$0, %rax    # i = 0
.Lloop_i:
	movq	$0, %rbx   # j = 0
.Lloop_j:
	movsd	$0.0, %xmm4  # accumulator = 0.0

	movq	$0, %r10    # k = 0
.Lloop_k:
	# Load A[i*nk + k]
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

	# Accumulate: acc += A[i][k] * B[k][j]
	mulsd	%xmm6, %xmm5   # xmm5 = A[i][k] * B[k][j]
	addsd	%xmm5, %xmm4   # acc += product

	# Next k
	addq	$1, %r10
	cmpq	%r14, %r10
	jl	.Lloop_k

	# Now compute C[i*nj+j] = alpha*acc + beta*C[i*nj+j]
	movq	%rax, %r11
	imulq	%r13, %r11    # r11 = i * nj
	addq	%rbx, %r11    # r11 = i*nj + j
	shlq	$3, %r11      # r11 = (i*nj+j)*8

	# Load current C[i*nj+j]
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
	# Restore callee-saved XMM registers
	movdqa	-16(%rsp), %xmm6
	movdqa	-32(%rsp), %xmm7
	movdqa	-48(%rsp), %xmm8
	movdqa	-64(%rsp), %xmm9
	movdqa	-80(%rsp), %xmm10
	movdqa	-96(%rsp), %xmm11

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
