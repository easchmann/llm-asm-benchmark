	.text
	.globl bicg
	.type bicg, @function
	.section .note.GNU-stack, "", @progbits

bicg:
	# Save callee-saved registers we will modify
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Arguments (System V x86-64):
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# 8(%rsp) = r  (7th argument, on stack)

	# Load arguments into registers
	movq    %rdi, %r12      # r12 = m
	movq    %rsi, %r13      # r13 = n
	movq    %rcx, %r15      # r15 = s_base
	movq    %r8,  %rbx      # rbx = q_base
	movq    %r9,  %r14      # r14 = p_base
	movq    8(%rsp), %r11   # r11 = r_ptr

	# 1. Initialize s to zero
	# for j = 0; j < m; j++ s[j] = 0.0
	movq    %r15, %rax
	movq    %r12, %rcx
	cmpq    $0, %rcx
	jle     .L_s_init_done
.L_s_init_vec:
	cmpq    $8, %rcx
	jl      .L_s_init_tail
	vxorpd  %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rax)
	vaddq   $32, %rax
	vsubq   $8, %rcx
	jmp     .L_s_init_vec
.L_s_init_tail:
	cmpq    $0, %rcx
	jle     .L_s_init_done
	xorpd   %xmm0, %xmm0
	movsd   %xmm0, (%rax)
	decq    %rcx
	jg      .L_s_init_tail
.L_s_init_done:

	# 2. Outer loop: for i = 0; i < n; i++
	cmpq    $0, %r13
	jle     .L_done

.L_outer:
	# Load r[i]
	movsd   (%r11), %xmm1
	addq    $8, %r11

	# Setup pointers for inner loop
	movq    %r15, %r10       # r10 = s_ptr (start of s)
	movq    %r14, %r9        # r9  = p_ptr (start of p)
	movq    %rdx, %r11       # r11 = A_row_ptr (start of row i)

	# Reset dot product accumulator
	vxorpd  %ymm6, %ymm6, %ymm6

	# Inner loop counter
	movq    %r12, %rcx       # rcx = m

	# Vectorized inner loop (process 8 doubles at a time)
	cmpq    $8, %rcx
	jl      .L_scalar_remainder

.L_vec_loop:
	# Load 8 doubles from A row
	vmovupd (%r11), %ymm0

	# Compute A * p and add to accumulator
	vmovupd (%r9), %ymm4
	vmulpd  %ymm0, %ymm4, %ymm3
	vaddpd  %ymm6, %ymm3, %ymm6

	# Compute A * r[i] and add to s
	vmulpd  %ymm0, %ymm1, %ymm2   # ymm2 = A * r[i] (scalar broadcast via 3-operand form)
	vmovupd (%r10), %ymm5
	vaddpd  %ymm2, %ymm5, %ymm2
	vmovupd %ymm2, (%r10)

	# Advance pointers
	addq    $64, %r11      # A_row_ptr += 64 (8 doubles)
	addq    $64, %r10      # s_ptr += 64
	addq    $64, %r9       # p_ptr += 64
	subq    $8, %rcx

	cmpq    $8, %rcx
	jge     .L_vec_loop

.L_scalar_remainder:
	# Handle remaining 0-7 elements
	testq   %rcx, %rcx
	jle     .L_end_inner

.L_scalar_loop:
	# Load A[j]
	movsd   (%r11), %xmm0

	# Dot product: acc += A[j] * p[j]
	movsd   (%r9), %xmm2
	mulsd   %xmm0, %xmm2
	addsd   %xmm6, %xmm2
	movsd   %xmm2, %xmm6

	# s update: s[j] += r[i] * A[j]
	movsd   (%r10), %xmm3
	mulsd   %xmm1, %xmm0     # xmm0 = r[i] * A[j]
	addsd   %xmm3, %xmm0     # xmm0 = s[j] + r[i] * A[j]
	movsd   %xmm0, (%r10)

	# Advance pointers
	addq    $8, %r11
	addq    $8, %r10
	addq    $8, %r9
	decq    %rcx
	jg      .L_scalar_loop

.L_end_inner:
	# Reduce accumulator ymm6 to scalar
	# ymm6 = [a0, a1, a2, a3, b0, b1, b2, b3] where a,b are partial sums from two halves
	# Actually, since we're using 256-bit, all 8 lanes accumulated.
	# Reduce: extract upper 128, add to lower
	vextractf128 $1, %ymm6, %xmm0
	vaddpd  %xmm0, %xmm6, %xmm6
	# Now xmm6 = [s0, s1, s2, s3]
	# Reduce further
	vshufpd $0x1, %xmm6, %xmm6, %xmm0
	vaddpd  %xmm0, %xmm6, %xmm6
	# xmm6[0] = total sum

	# Store to q[i]
	movsd   %xmm6, (%rbx)
	addq    $8, %rbx

	# Advance A base pointer to next row
	# rdx = A_base, advance by m*8
	leaq    (%rdx, %r12, 8), %rdx

	decq    %r13
	jg      .L_outer

.L_done:
	# Restore callee-saved registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size bicg, .-bicg
