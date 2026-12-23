	.text
	.globl gemver
	.type gemver, @function

	# System V x86-64 argument mapping:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rsi = A
	# %rdx = u1
	# %rcx = v1
	# %r8  = u2
	# %r9  = v2
	# (%rsp)      = w
	# 8(%rsp)     = x
	# 16(%rsp)    = y
	# 24(%rsp)    = z

gemver:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %r8
	pushq   %r9
	subq    $48, %rsp           # Allocate space for xmm14, xmm15, and padding to maintain alignment

	# Save callee-saved XMM registers
	movaps  %xmm14, -32(%rsp)
	movaps  %xmm15, -40(%rsp)

	# --- Load and organize arguments into registers ---
	# Current RSP = original_RSP - 80 - 48 = original_RSP - 128
	# Original stack args are at:
	# w:  original_RSP + 0   -> current_RSP + 128
	# x:  original_RSP + 8   -> current_RSP + 136
	# y:  original_RSP + 16  -> current_RSP + 144
	# z:  original_RSP + 24  -> current_RSP + 152

	movq    %rdi, %r15          # r15 = n
	movq    %rsi, %rbx          # rbx = A
	movq    %rdx, %r12          # r12 = u1
	movq    %rcx, %r13          # r13 = v1
	movq    %r8,  %r14          # r14 = u2
	movq    %r9,  %r11          # r11 = v2

	movq    128(%rsp), %r10     # r10 = w
	movq    136(%rsp), %r9      # r9  = x
	movq    144(%rsp), %r8      # r8  = y
	movq    152(%rsp), %rdi     # rdi = z

	# Move alpha and beta to callee-saved XMMs
	movapd  %xmm0, %xmm14       # alpha
	movapd  %xmm1, %xmm15       # beta

	# --- Step 1: A = A + u1 v1^T + u2 v2^T ---
	# Loop i from 0 to n-1
	movq    $0, %rax            # rax = i

.Lstep1_outer:
	cmpq    %r15, %rax
	jge     .Lstep1_end
	# i is in %rax

	# Load u1[i] and u2[i]
	movsd   8*(%r12, %rax), %xmm0   # u1[i]
	movsd   8*(%r14, %rax), %xmm1   # u2[i]
	# Note: 8*(reg, reg) is valid syntax for scale 8

	# Initialize pointers for inner loop
	# A_row_start = A + i * n * 8
	movq    %rax, %rcx
	imulq   %r15, %rcx
	leaq    (%rbx, %rcx, 8), %rdx   # rdx = pointer to A[i][0]

	# Pointers for v1, v2
	movq    %r13, %rsi              # rsi = v1
	movq    %r11, %r11              # r11 = v2 (already there)
	movq    %r15, %rcx              # rcx = remaining j count (n)

.Lstep1_inner:
	testq   %rcx, %rcx
	jle     .Lstep1_rem
	cmpq    $4, %rcx
	jl      .Lstep1_rem

	# Process 4 elements
	vmovupd (%rsi), %ymm2           # v1[4]
	vmovupd (%r11), %ymm3           # v2[4]
	vmovupd (%rdx), %ymm4           # A_row[4]

	vbroadcastsd %xmm0, %ymm5      # u1[i]
	vbroadcastsd %xmm1, %ymm6      # u2[i]

	vmulpd %ymm5, %ymm2, %ymm5     # u1 * v1
	vmulpd %ymm6, %ymm3, %ymm6     # u2 * v2
	vaddpd %ymm5, %ymm6, %ymm5     # u1*v1 + u2*v2
	vaddpd %ymm5, %ymm4, %ymm4     # A + update
	vmovupd %ymm4, (%rdx)

	addq    $32, %rdx
	addq    $32, %rsi
	addq    $32, %r11
	subq    $4, %rcx
	jmp     .Lstep1_inner

.Lstep1_rem:
.Lstep1_rem_loop:
	testq   %rcx, %rcx
	jle     .Lstep1_next_row
	# Scalar remainder
	movsd   (%rsi), %xmm2
	movsd   (%r11), %xmm3
	movsd   (%rdx), %xmm4
	vmulsd  %xmm0, %xmm2, %xmm2
	vmulsd  %xmm1, %xmm3, %xmm3
	vaddsd  %xmm2, %xmm3, %xmm2
	vaddsd  %xmm2, %xmm4, %xmm4
	movsd   %xmm4, (%rdx)
	addq    $8, %rdx
	addq    $8, %rsi
	addq    $8, %r11
	decq    %rcx
	jmp     .Lstep1_rem_loop

.Lstep1_next_row:
	incq    %rax
	jmp     .Lstep1_outer
.Lstep1_end:

	# --- Step 2: x = x + beta A^T y + z ---
	# Outer loop over k (columns of A^T, which are rows of x)
	# Vectorize over k in steps of 4.
	# x_new[k..k+3] = x[k..k+3] + beta * (A^T y)[k..k+3] + z[k..k+3]
	# (A^T y)[k] = sum_{j=0}^{n-1} A[j][k] * y[j]

	movq    $0, %rax                # rax = k_base

.Lstep2_outer:
	cmpq    %r15, %rax
	jge     .Lstep2_end
	# Check if we can process 4 k's
	movq    %r15, %rcx
	subq    %rax, %rcx
	cmpq    $4, %rcx
	jl      .Lstep2_scalar_start

	# Vectorized part for 4 k's
	vxorpd  %xmm0, %xmm0            # acc_vec = 0 (ymm0 uses lower 128 bits, but vaddpd works on ymm? No, vaddpd is YMM YMM YMM or XMM XMM XMM. We need to clear the whole YMM0.)
	vxorpd  %ymm0, %ymm0            # Correctly clear YMM0
	movq    $0, %r11                # r11 = j (inner loop counter)

.Lstep2_inner_vec:
	cmpq    %r15, %r11
	jge     .Lstep2_inner_vec_end
	# j is in r11
	# Load y[j]
	movsd   8*(%r8, %r11), %xmm1   # y[j]
	# Calculate A row offset: j*n + k_base
	movq    %r11, %rcx
	imulq   %r15, %rcx
	addq    %rax, %rcx              # rcx = j*n + k_base
	leaq    (%rbx, %rcx, 8), %rdx   # rdx = &A[j*n + k_base]

	vmovupd (%rdx), %ymm2           # A[j][k_base..k_base+3]
	vbroadcastsd %xmm1, %ymm3
	vmulpd  %ymm2, %ymm3, %ymm2     # A_row * y[j]
	vaddpd  %ymm2, %ymm0, %ymm0     # acc += ...

	incq    %r11
	jmp     .Lstep2_inner_vec

.Lstep2_inner_vec_end:
	# Now update x[k_base..k_base+3]
	leaq    8*(%r9, %rax), %rdx    # rdx = x + k_base
	leaq    8*(%rdi, %rax), %rsi   # rsi = z + k_base
	vmovupd (%rdx), %ymm4           # x[4]
	vmovupd (%rsi), %ymm5           # z[4]
	vmulpd  %ymm15, %ymm0, %ymm6    # beta * acc (broadcast beta? No, beta is in xmm15, which is scalar. vmulpd expects ymm/y. We need to broadcast beta.)
	# Fix: Broadcast beta
	vbroadcastsd %xmm15, %ymm7
	vmulpd  %ymm7, %ymm0, %ymm6    # beta * acc
	vaddpd  %ymm4, %ymm6, %ymm6     # x + beta*acc
	vaddpd  %ymm5, %ymm6, %ymm6     # + z
	vmovupd %ymm6, (%rdx)

	addq    $4, %rax
	jmp     .Lstep2_outer

.Lstep2_scalar_start:
	# Handle remaining k's scalarly
.Lstep2_scalar_loop:
	cmpq    %r15, %rax
	jge     .Lstep2_end
	# k = rax
	# acc = 0
	vxorpd  %xmm0, %xmm0            # acc = 0
	movq    $0, %r11                # j

.Lstep2_scalar_inner:
	cmpq    %r15, %r11
	jge     .Lstep2_scalar_inner_end
	movsd   8*(%r8, %r11), %xmm1   # y[j]
	movq    %r11, %rcx
	imulq   %r15, %rcx
	addq    %rax, %rcx
	leaq    (%rbx, %rcx, 8), %rdx   # &A[j*n + k]
	movsd   (%rdx), %xmm2           # A[j][k]
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm0, %xmm0
	incq    %r11
	jmp     .Lstep2_scalar_inner

.Lstep2_scalar_inner_end:
	# x[k] = x[k] + beta * acc + z[k]
	leaq    8*(%r9, %rax), %rdx    # x + k
	leaq    8*(%rdi, %rax), %rsi   # z + k
	vmulsd  %xmm15, %xmm0, %xmm1    # beta * acc
	vaddsd  (%rdx), %xmm1, %xmm1    # x[k] + beta*acc
	vaddsd  (%rsi), %xmm1, %xmm1    # + z[k]
	movsd   %xmm1, (%rdx)

	incq    %rax
	jmp     .Lstep2_scalar_loop

.Lstep2_end:

	# --- Step 3: w = w + alpha A x ---
	# Outer loop over i (rows of A, elements of w)
	# w[i] = w[i] + alpha * sum_{j=0}^{n-1} A[i][j] * x[j]

	movq    $0, %rax                # rax = i

.Lstep3_outer:
	cmpq    %r15, %rax
	jge     .Lstep3_end

	# Initialize accumulator
	vxorpd  %ymm0, %ymm0            # acc_vec = 0

	# Pointers for inner loop
	movq    %rax, %rcx
	imulq   %r15, %rcx
	leaq    (%rbx, %rcx, 8), %rdx   # rdx = A row i
	movq    %r9, %rsi               # rsi = x
	movq    %r15, %r11              # r11 = j count (n)
	vxorpd  %xmm13, %xmm13          # rem_acc = 0

.Lstep3_inner:
	testq   %r11, %r11
	jle     .Lstep3_rem
	cmpq    $4, %r11
	jl      .Lstep3_rem

	vmovupd (%rdx), %ymm1           # A[i][j..j+3]
	vmovupd (%rsi), %ymm2           # x[j..j+3]
	vmulpd  %ymm1, %ymm2, %ymm2     # product
	vaddpd  %ymm2, %ymm0, %ymm0     # accumulate

	addq    $32, %rdx
	addq    $32, %rsi
	subq    $4, %r11
	jmp     .Lstep3_inner

.Lstep3_rem:
.Lstep3_rem_loop:
	testq   %r11, %r11
	jle     .Lstep3_reduce
	movsd   (%rdx), %xmm1
	movsd   (%rsi), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm13, %xmm13

	addq    $8, %rdx
	addq    $8, %rsi
	decq    %r11
	jmp     .Lstep3_rem_loop

.Lstep3_reduce:
	# Reduce %ymm0 to scalar
	vextractf128 $1, %ymm0, %xmm1   # high 128 bits
	vaddpd  %xmm0, %xmm1, %xmm0     # sum of 4 lanes -> 2 lanes in xmm0
	vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> 1 lane (low double)
	vaddsd  %xmm13, %xmm0, %xmm0    # add remainder scalar

	# w[i] = w[i] + alpha * dot
	leaq    8*(%r10, %rax), %rdx   # w + i
	vmulsd  %xmm14, %xmm0, %xmm1   # alpha * dot
	vaddsd  (%rdx), %xmm1, %xmm1
	movsd   %xmm1, (%rdx)

	incq    %rax
	jmp     .Lstep3_outer

.Lstep3_end:

	# --- Epilogue ---
	# Restore registers
	movaps  -32(%rsp), %xmm14
	movaps  -40(%rsp), %xmm15
	addq    $48, %rsp
	popq    %r9
	popq    %r8
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size gemver, .-gemver
