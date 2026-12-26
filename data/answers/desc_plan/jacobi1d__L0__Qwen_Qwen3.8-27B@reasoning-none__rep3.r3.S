	.text
	.globl jacobi1d
	.type jacobi1d, @function

	.align 4
.Ldouble_1_0:
	.double 1.0
	.align 4
.Ldouble_3_0:
	.double 3.0
	.text

jacobi1d:
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Stack frame for constants
	# We need 32 bytes for vector inv3 and 8 bytes for scalar inv3
	# Align to 16 bytes: 48 bytes total
	subq $48, %rsp

	# Save input arguments to callee-saved registers
	movq %rdi, %r15   # tsteps
	movq %rsi, %r12   # n
	movq %rdx, %r13   # A
	movq %rcx, %r14   # B

	# Compute inv3 = 1.0 / 3.0
	movsd .Ldouble_1_0(%rip), %xmm0
	divsd .Ldouble_3_0(%rip), %xmm0

	# Store scalar inv3 at [rsp + 0]
	movsd %xmm0, 0(%rsp)

	# Create vector inv3 at [rsp + 16]
	vbroadcastsd 0(%rsp), %ymm0
	vmovupd 16(%rsp), %ymm0

	# Initialize outer loop counter
	xorl %ebx, %ebx   # t = 0

.Louter_loop:
	cmpq %r15, %rbx
	jge .Lend_outer

	# M = n - 2 (number of interior points)
	movq %r12, %rax
	subq $2, %rax
	movq %rax, %r11   # r11 = M

	# ====================================================
	# Inner Loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	# ====================================================

	# Check if we can vectorize (need at least 8 elements)
	cmpq $8, %r11
	jl .La_b_scalar_only

	# num_vec = (M - 8) / 8 + 1
	movq %r11, %r8
	subq $8, %r8
	shrq $3, %r8
	incq %r8          # r8 = num_vec

	# Initialize pointers for the first vector (i=1)
	# We need A[i-1], A[i], A[i+1]
	# For i=1: A[0], A[1], A[2]
	leaq 0(%r13), %rcx     # rcx = &A[0]  (for A[i-1])
	leaq 8(%r13), %rdx     # rdx = &A[1]  (for A[i])
	leaq 16(%r13), %r9     # r9  = &A[2]  (for A[i+1])
	leaq 8(%r14), %r10     # r10 = &B[1]  (destination)

	# Load vector constant
	vmovupd 16(%rsp), %ymm1

.La_b_vec_loop:
	# Load the three shifted arrays
	vmovupd (%rcx), %ymm0
	vmovupd (%rdx), %ymm2
	vmovupd (%r9), %ymm3

	# Compute (A[i-1] + A[i] + A[i+1])
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0

	# Divide by 3
	vmulpd %ymm1, %ymm0, %ymm0

	# Store to B[i]
	vmovupd (%r10), %ymm0

	# Advance pointers by 8 doubles (64 bytes)
	addq $64, %rcx
	addq $64, %rdx
	addq $64, %r9
	addq $64, %r10

	# Loop control
	decq %r8
	jnz .La_b_vec_loop

	# Handle scalar remainder
	# The last full vector ended at index i_last = 1 + 8*(num_vec-1) + 7 = 8*num_vec
	# So the next index is 8*num_vec + 1
	# We have already processed up to index 8*num_vec (inclusive).
	# We need to process from 8*num_vec + 1 to M.
	# Since the vector loop just finished, our pointer r10 is pointing to &B[1 + 8*num_vec].
	# The current index i in the scalar loop should start at 1 + 8*num_vec.
	# Wait, let's re-verify indices.
	# Vector 1 covers i=1..8. Stores to B[1]..B[8].
	# Pointer r10 started at &B[1], incremented 64 bytes (8 doubles) after storing to B[1]..B[8].
	# Now r10 points to &B[9].
	# So the next scalar index is i=9.
	# General case: after k vectors, r10 points to &B[1 + 8*k].
	# The next scalar index is i = 1 + 8*k.
	# We stop when i > M.

	movq %r10, %rax
	subq %r14, %rax
	shrq $3, %rax        # rax = (r10 - r14) / 8 = 1 + 8 * num_vec
	movq %rax, %rcx      # rcx = current index i

	cmpq %r11, %rcx
	jg .Lb_a_start       # If i > M, skip to next stage

.La_b_scalar_rem:
	# Scalar computation for B[i]
	# Load A[i-1], A[i], A[i+1]
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 8(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	# Multiply by inv3
	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	# Store to B[i]
	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)

	# Next
	incq %rcx
	cmpq %r11, %rcx
	jle .La_b_scalar_rem   # Continue while i <= M

	jmp .Lb_a_start

.La_b_scalar_only:
	# No vectorization, do all M elements scalar
	movq $1, %rcx        # i = 1
	cmpq %r11, %rcx
	jg .Lb_a_start       # If M < 1 (impossible given n>=3, but safe)

.La_b_scalar_all:
	# Scalar computation for B[i]
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 8(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	cmpq %r11, %rcx
	jle .La_b_scalar_all   # Continue while i <= M

	jmp .Lb_a_start

	# ====================================================
	# Inner Loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	# ====================================================

.Lb_a_start:
	# Check if we can vectorize
	cmpq $8, %r11
	jl .Lb_a_scalar_only

	# num_vec = (M - 8) / 8 + 1
	movq %r11, %r8
	subq $8, %r8
	shrq $3, %r8
	incq %r8          # r8 = num_vec

	# Initialize pointers for the first vector (i=1)
	# We need B[i-1], B[i], B[i+1]
	# For i=1: B[0], B[1], B[2]
	leaq 0(%r14), %rcx     # rcx = &B[0]
	leaq 8(%r14), %rdx     # rdx = &B[1]
	leaq 16(%r14), %r9     # r9  = &B[2]
	leaq 8(%r13), %r10     # r10 = &A[1] (destination)

	vmovupd 16(%rsp), %ymm1

.Lb_a_vec_loop:
	vmovupd (%rcx), %ymm0
	vmovupd (%rdx), %ymm2
	vmovupd (%r9), %ymm3

	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vmulpd %ymm1, %ymm0, %ymm0

	vmovupd (%r10), %ymm0

	addq $64, %rcx
	addq $64, %rdx
	addq $64, %r9
	addq $64, %r10

	decq %r8
	jnz .Lb_a_vec_loop

	# Handle scalar remainder
	# r10 points to &A[1 + 8*num_vec]
	movq %r10, %rax
	subq %r13, %rax
	shrq $3, %rax        # rax = 1 + 8 * num_vec
	movq %rax, %rcx      # rcx = current index i

	cmpq %r11, %rcx
	jg .Lnext_outer      # If i > M, skip

.Lb_a_scalar_rem:
	# Scalar computation for A[i]
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 8(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	cmpq %r11, %rcx
	jle .Lb_a_scalar_rem   # Continue while i <= M

	jmp .Lnext_outer

.Lb_a_scalar_only:
	# No vectorization
	movq $1, %rcx
	cmpq %r11, %rcx
	jg .Lnext_outer

.Lb_a_scalar_all:
	# Scalar computation for A[i]
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 8(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	leaq 0(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	cmpq %r11, %rcx
	jle .Lb_a_scalar_all

.Lnext_outer:
	incq %rbx
	jmp .Louter_loop

.Lend_outer:
	addq $48, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
