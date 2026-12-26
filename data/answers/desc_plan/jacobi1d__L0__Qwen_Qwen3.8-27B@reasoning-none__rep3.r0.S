	.text
	.globl jacobi1d
	.type jacobi1d, @function

# 1.0
	.section .rodata
.Ldouble_1_0:
	.double 1.0
	.align 6
.Ldouble_3_0:
	.double 3.0
	.text

jacobi1d:
	# Save callee-saved registers: rbx, r12, r13, r14, r15
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Stack frame: align to 32 bytes.
	# 5 pushes (40 bytes) -> rsp is 8 mod 32.
	# We want rsp mod 32 == 8 at the point of AVX instructions?
	# System V ABI requires stack alignment 16 before CALL.
	# For SIMD, it's good to have 32.
	# Current rsp: 48 - 40 = 8 mod 32.
	# If we subtract 88, new rsp = 8 - 88 = -80 = 16 mod 32.
	# So subtract 88.
	subq $88, %rsp

	# Save input arguments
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

	# ---- Inner Loop 1: A -> B ----
	# Compute M = n - 2
	movq %r12, %rax
	leaq -2(%rax), %rax  # rax = M

	# Check if M >= 8
	cmpl $8, %eax
	jl .La_b_scalar  # If M < 8, go to scalar only

	# Compute num_vec = (M - 8) / 8 + 1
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
	movq %r13, %rax
	leaq 0(%rax), %rax   # rax = ptr to A[0]
	movq %rax, %rcx      # rcx = ptrA0
	leaq 8(%rax), %rax   # rax = ptr to A[1]
	movq %rax, %rdx      # rdx = ptrA1
	leaq 16(%rcx), %rax  # rax = ptr to A[2]
	movq %rax, %r9       # r9 = ptrA2
	movq %r14, %rax
	leaq 8(%rax), %rax   # rax = ptr to B[1]
	movq %rax, %r10      # r10 = ptrB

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
	# Let's check if M > 8 * num_vec.
	# M was in rax at the start of this block? No, rax was modified.
	# Let's recompute or track.
	# We have num_vec in r8.
	# start_scalar = 1 + 8 * num_vec.
	# We compare M with start_scalar - 1.
	movq %r8, %rax
	shlq $3, %rax       # 8 * num_vec
	addq $1, %rax       # 1 + 8 * num_vec
	cmpq %rax, %r12     # M = n - 2. Wait, we need to compare M with rax - 1?
	subq $2, %r12       # r12 = M
	# We want to iterate i from rax to r12.
	# If rax > r12, loop is empty.
	# Let's set up a scalar loop.
	# Current i = rax.
	# Move rax to a register to use as index.
	movq %rax, %rcx     # rcx = current i

.La_b_scalar_loop:
	cmpq %r12, %rcx
	jg .Lb_a_start      # If i > M, done

	# Calculate addresses
	# A[i-1] = r13 + (i-1)*8
	# A[i]   = r13 + i*8
	# A[i+1] = r13 + (i+1)*8
	# B[i]   = r14 + i*8

	# Use rdx, r9, r10 as temp pointers?
	# We can compute offsets.
	movq %rcx, %rax
	decq %rax           # i-1
	salq $3, %rax       # (i-1)*8
	addq %r13, %rax     # ptr to A[i-1]
	movsd (%rax), %xmm0

	movq %rcx, %rax
	salq $3, %rax       # i*8
	addq %r13, %rax     # ptr to A[i]
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movq %rcx, %rax
	incq %rax           # i+1
	salq $3, %rax       # (i+1)*8
	addq %r13, %rax     # ptr to A[i+1]
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	# Load scalar inv3
	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	# Store to B[i]
	movq %rcx, %rax
	salq $3, %rax       # i*8
	addq %r14, %rax     # ptr to B[i]
	movsd %xmm0, (%rax)

	# Increment i
	incq %rcx
	jmp .La_b_scalar_loop

.La_b_scalar:
	# M < 8, so no vector. Just scalar loop for i=1 to M.
	movq $1, %rcx       # i = 1
	cmpq %r12, %rcx
	jg .Lb_a_start      # If M < 1, skip (but n>=3 so M>=1)

	# Note: we modified r12? No, in the vector path we modified r12.
	# In this path (M<8), we didn't modify r12 yet.
	# Wait, in the vector path above, we did `subq $2, %r12`.
	# Here, r12 is still n.
	# Let's fix r12 to be M for consistency? Or just use n-2.
	# Let's calculate M again or just use r12-2.
	# For simplicity, let's update r12 to M here too.
	subq $2, %r12       # r12 = M

.La_b_scalar_cont:
	cmpq %r12, %rcx
	jg .Lb_a_start

	movq %rcx, %rax
	decq %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm0

	movq %rcx, %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movq %rcx, %rax
	incq %rax
	salq $3, %rax
	addq %r13, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	movq %rcx, %rax
	salq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	jmp .La_b_scalar_cont

.Lb_a_start:
	# ---- Inner Loop 2: B -> A ----
	# Now r12 holds M (n-2) because we updated it in either path above.
	# Let's verify.
	# Path 1 (Vec): r12 was n, then `subq $2, %r12` was executed. Yes.
	# Path 2 (Scalar <8): r12 was n, then `subq $2, %r12` was executed. Yes.
	# So r12 is M.

	movq %r12, %rax
	cmpl $8, %eax
	jl .Lb_a_scalar

	# num_vec = (M - 8) / 8 + 1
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
	movq %r14, %rax
	leaq 0(%rax), %rax   # rax = ptr to B[0]
	movq %rax, %rcx      # rcx = ptrB0
	leaq 8(%rax), %rax   # rax = ptr to B[1]
	movq %rax, %rdx      # rdx = ptrB1
	leaq 16(%rcx), %rax  # rax = ptr to B[2]
	movq %rax, %r9       # r9 = ptrB2
	movq %r13, %rax
	leaq 8(%rax), %rax   # rax = ptr to A[1]
	movq %rax, %r10      # r10 = ptrA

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
	movq %rax, %rcx       # i = 1 + 8 * num_vec

.Lb_a_scalar_loop:
	cmpq %r12, %rcx
	jg .Lnext_outer

	movq %rcx, %rax
	decq %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm0

	movq %rcx, %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movq %rcx, %rax
	incq %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	movq %rcx, %rax
	salq $3, %rax
	addq %r13, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	jmp .Lb_a_scalar_loop

.Lb_a_scalar:
	movq $1, %rcx
	cmpq %r12, %rcx
	jg .Lnext_outer

.Lb_a_scalar_cont:
	cmpq %r12, %rcx
	jg .Lnext_outer

	movq %rcx, %rax
	decq %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm0

	movq %rcx, %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movq %rcx, %rax
	incq %rax
	salq $3, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1
	addsd %xmm1, %xmm0

	movsd 0(%rsp), %xmm1
	mulsd %xmm1, %xmm0

	movq %rcx, %rax
	salq $3, %rax
	addq %r13, %rax
	movsd %xmm0, (%rax)

	incq %rcx
	jmp .Lb_a_scalar_cont

.Lnext_outer:
	incq %rbx
	jmp .Louter_loop

.Lend:
	addq $88, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi1d, .-jacobi1d
	.ident "GCC: (GNU) 4.8.0"
	.section .note.GNU-stack,"",@progbits
