	.text
	.globl jacobi1d
	.type jacobi1d, @function

# Constants
	.align 3
.Ldouble_1_0:
	.double 1.0
	.align 3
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
	pushq %r11
	pushq %r10
	pushq %r9

	# Stack frame
	# 7 pushes = 56 bytes. rsp is now 56 mod 32 = 24.
	# We want 16-byte alignment for potential stack spills or just good practice.
	# 24 + 8 = 32 = 0 mod 32.
	subq $8, %rsp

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

	# Create vector inv3 at [rsp + 32]
	vbroadcastsd 0(%rsp), %ymm0
	vmovupd 32(%rsp), %ymm0

	# rbx = 0 (outer loop counter t)
	xorl %ebx, %ebx

.Louter_loop:
	cmpq %r15, %rbx
	jge .Lend

	# Save n to r11 so we can modify r12 (M) without losing n if needed, 
	# though we only need M here.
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
	incl %eax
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
	vmovupd 32(%rsp), %ymm1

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
	movq %r8, %rax
	shlq $3, %rax       # 8 * num_vec
	addq $1, %rax       # start index for scalar part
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
	salq $3, %rcx       # rax = i*8 (reusing rcx value) -- wait, we need i*8.
	# Let's redo this part cleanly to avoid clobbering rcx before increment
	# Actually, rcx is the index i.
	# ptr to B[i] = r14 + i*8
	# We can compute offset in a temp reg.
	
	# Correction: I modified rax. I need i*8.
	# Let's just use the original rcx value.
	# I will re-compute the store address properly.
	# Since I overwrote rax, I'll just use lea.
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
	incl %eax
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

	vmovupd 32(%rsp), %ymm1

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
	movq %r8, %rax
	shlq $3, %rax
	addq $1, %rax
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
	addq $8, %rsp
	popq %r9
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi1d, .-jacobi1d
	.ident "GCC: (GNU) 4.8.0"
	.section .note.GNU-stack,"",@progbits
