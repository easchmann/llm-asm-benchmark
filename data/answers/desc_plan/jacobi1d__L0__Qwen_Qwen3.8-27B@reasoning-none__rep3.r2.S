	.text
	.globl jacobi1d
	.type jacobi1d, @function

# Constants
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

	# Save volatile registers we use
	pushq %rbp
	pushq %r9
	pushq %r10
	pushq %r11

	# Stack frame: 8 * 8 = 64 bytes for pushes.
	# rsp is now 64 mod 32 = 0. Aligned.
	# We need space for scalar_inv3 (16 bytes) and vector_inv3 (32 bytes).
	# Total 48 bytes.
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

	# rbx = 0 (outer loop counter t)
	xorl %ebx, %ebx

.Louter_loop:
	cmpq %r15, %rbx
	jge .Lend

	# Save n to r11 so we can modify r12 (M) without losing n if needed
	movq %r12, %r11   # r11 = n

	# ---- Inner Loop 1: A -> B ----
	# Compute M = n - 2
	subq $2, %r12    # r12 = M

	# Check if M >= 8
	cmpq $8, %r12
	jl .La_b_scalar  # If M < 8, go to scalar only

	# Compute num_vec = (M - 8) / 8 + 1
	movq %r12, %rax
	subq $8, %rax
	shrq $3, %rax
	incq %rax
	movq %rax, %r8  # r8 = num_vec

	# Initialize addresses
	# i starts at 1.
	# A[i-1] -> A[0] -> r13 + 0
	# A[i]   -> A[1] -> r13 + 8
	# A[i+1] -> A[2] -> r13 + 16
	# B[i]   -> B[1] -> r14 + 8
	movq %r13, %rcx      # rcx = ptrA0 (A[0])
	leaq 8(%rcx), %rdx   # rdx = ptrA1 (A[1])
	leaq 16(%rcx), %r9   # r9 = ptrA2 (A[2])
	movq %r14, %r10
	leaq 8(%r10), %r10   # r10 = ptrB (B[1])

	# Load vector inv3
	vmovupd 16(%rsp), %ymm1

.La_b_vec_loop:
	# Load
	vmovupd (%rcx), %ymm0  # A[i-1]...A[i+6]
	vmovupd (%rdx), %ymm2  # A[i]...A[i+7]
	vmovupd (%r9), %ymm3   # A[i+1]...A[i+8]

	# Add
	vaddpd %ymm2, %ymm0, %ymm0  # A[i-1] + A[i]
	vaddpd %ymm3, %ymm0, %ymm0  # + A[i+1]

	# Multiply by inv3
	vmulpd %ymm1, %ymm0, %ymm0

	# Store
	vmovupd (%r10), %ymm0

	# Increment pointers by 64 bytes
	addq $64, %rcx
	addq $64, %rdx
	addq $64, %r9
	addq $64, %r10

	# Decrement counter
	decq %r8
	jnz .La_b_vec_loop

	# Check if scalar remainder exists
	# We processed 8 * num_vec elements.
	# The indices processed are 1 to 8*num_vec.
	# We need to process i from 1 + 8*num_vec to M.
	# r8 is now 0, so we need to recalculate or save num_vec before decrementing.
	# Let's use r10 to store num_vec before the loop, or recalculate.
	# Actually, we can just use the pointer r10 which is now at B[1 + 8*num_vec].
	# But we need the index i to compare with M.
	# Let's save num_vec in r11? No, r11 is n.
	# Let's use rax to store num_vec before the loop.
	# I will restructure: save num_vec in r10? No, r10 is pointer.
	# Let's use rbp to store num_vec.

	# Wait, I didn't save num_vec. Let me fix the code by saving it.
	# For now, let's assume we can recompute or use the pointer offset.
	# The scalar loop starts at i such that B[i] is at r10.
	# r10 = r14 + 8 * (1 + 8 * num_vec).
	# So i = (r10 - r14) / 8.
	# Let's compute i from r10.
	movq %r10, %rax
	subq %r14, %rax
	shrq $3, %rax     # rax = i

	cmpq %r12, %rax
	jg .Lb_a_start      # If start > M, no scalar work

	movq %rax, %rcx     # rcx = current i

.La_b_scalar_loop:
	cmpq %r12, %rcx
	jg .Lb_a_start      # If i > M, done

	# Calculate addresses
	# A[i-1] = r13 + (i-1)*8
	# A[i]   = r13 + i*8
	# A[i+1] = r13 + (i+1)*8
	# B[i]   = r14 + i*8

	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax     # ptr to A[i-1]
	movsd (%rax), %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r13, %rax     # ptr to A[i]
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 1(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax     # ptr to A[i+1]
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	# Load scalar inv3
	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	# Store to B[i]
	leaq (%rcx), %rax
	salq $3, %rax
	addq %r14, %rax     # ptr to B[i]
	movsd %xmm0, (%rax)

	# Increment i
	incq %rcx
	jmp .La_b_scalar_loop

.La_b_scalar:
	# M < 8, so no vector. Just scalar loop for i=1 to M.
	cmpq $1, %r12
	jl .Lb_a_start      # If M < 1, skip (but n>=3 so M>=1)

	movq $1, %rcx       # i = 1

.La_b_scalar_cont:
	cmpq %r12, %rcx
	jg .Lb_a_start

	# Calculate addresses
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 1(%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	jmp .La_b_scalar_cont

.Lb_a_start:
	# ---- Inner Loop 2: B -> A ----
	# r12 holds M (n-2)
	# r11 holds n (original)
	# We need to use B as source and A as destination.

	cmpq $8, %r12
	jl .Lb_a_scalar

	# num_vec = (M - 8) / 8 + 1
	movq %r12, %rax
	subq $8, %rax
	shrq $3, %rax
	incq %rax
	movq %rax, %r8

	# Initialize addresses
	# i starts at 1.
	# B[i-1] -> B[0] -> r14 + 0
	# B[i]   -> B[1] -> r14 + 8
	# B[i+1] -> B[2] -> r14 + 16
	# A[i]   -> A[1] -> r13 + 8
	movq %r14, %rcx      # rcx = ptrB0 (B[0])
	leaq 8(%rcx), %rdx   # rdx = ptrB1 (B[1])
	leaq 16(%rcx), %r9   # r9 = ptrB2 (B[2])
	movq %r13, %r10
	leaq 8(%r10), %r10   # r10 = ptrA (A[1])

	vmovupd 16(%rsp), %ymm1

.Lb_a_vec_loop:
	vmovupd (%rcx), %ymm0  # B[i-1]...
	vmovupd (%rdx), %ymm2  # B[i]...
	vmovupd (%r9), %ymm3   # B[i+1]...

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

	# Scalar remainder
	# r10 is now A[1 + 8*num_vec]
	movq %r10, %rax
	subq %r13, %rax
	shrq $3, %rax     # rax = i

	cmpq %r12, %rax
	jg .Lnext_outer

	movq %rax, %rcx       # i = 1 + 8 * num_vec

.Lb_a_scalar_loop:
	cmpq %r12, %rcx
	jg .Lnext_outer

	# Calculate addresses
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax       # ptr to B[i-1]
	movsd (%rax), %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r14, %rax       # ptr to B[i]
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 1(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax       # ptr to B[i+1]
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r13, %rax       # ptr to A[i]
	movsd %xmm0, (%rax)

	incq %rcx
	jmp .Lb_a_scalar_loop

.Lb_a_scalar:
	cmpq $1, %r12
	jl .Lnext_outer

	movq $1, %rcx

.Lb_a_scalar_cont:
	cmpq %r12, %rcx
	jg .Lnext_outer

	# Calculate addresses
	leaq -8(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	leaq 1(%rcx), %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	leaq (%rcx), %rax
	salq $3, %rax
	addq %r13, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	jmp .Lb_a_scalar_cont

.Lnext_outer:
	incq %rbx
	jmp .Louter_loop

.Lend:
	addq $48, %rsp
	popq %r11
	popq %r10
	popq %r9
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi1d, .-jacobi1d
	.ident "GCC: (GNU) 4.8.0"
	.section .note.GNU-stack,"",@progbits
