	.text
	.globl atax
	.type atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# System V:
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A
	#   %rcx = x
	#   %r8  = y
	#   %r9  = tmp

	# Save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12      # r12 = m
	movq    %rsi, %r13      # r13 = n
	movq    %rdx, %r14      # r14 = A
	movq    %rcx, %r15      # r15 = x
	movq    %r8,  %rbx      # rbx = y
	# tmp is in %r9, keep it

	# ---- Step 1: compute tmp = A*x ----
	# For each row i of A (i from 0 to m-1):
	#   tmp[i] = dot(A + i*n, x, n)

	xorl    %r10d, %r10d    # r10 = i = 0

.Lstep1_loop:
	cmpq    %r12, %r10
	jge     .Lstep1_done

	# Compute A_row pointer: r14 + i * n * 8
	movq    %r10, %rax
	imulq   %r13, %rax
	shlq    $3, %rax
	addq    %r14, %rax          # rax = &A[i*n]

	# r15 = x pointer
	# r13 = n
	# rax = A_row pointer

	# Zero accumulator in ymm0
	vpxor   %ymm0, %ymm0, %ymm0

	# j = 0
	xorl    %r11d, %r11d

.Ldot_inner:
	cmpq    %r13, %r11
	jge     .Ldot_end

	# Remaining = n - j
	movq    %r13, %rcx
	subq    %r11, %rcx
	cmpq    $4, %rcx
	jl      .Ldot_tail

	# Load 4 doubles from A_row + j*8 and x + j*8
	lea     (%rax, %r11, 8), %rdx    # rdx = &A_row[j]
	lea     (%r15, %r11, 8), %rcx    # rcx = &x[j]

	vmovapd 0(%rdx), %ymm1
	vmulpd  0(%rcx), %ymm1, %ymm1
	vaddpd  %ymm1, %ymm0, %ymm0

	addq    $4, %r11
	jmp     .Ldot_inner

.Ldot_tail:
	# Handle remaining 1-3 elements
	# r11 = j, rax = A_row base, r15 = x base, r13 = n
	# remaining = r13 - r11

	movq    %r13, %rcx
	subq    %r11, %rcx    # rcx = remaining count

.Ltail_loop:
	testq   %rcx, %rcx
	jz      .Ldot_end

	# Load A_row[j] and x[j]
	movsd   (%rax, %r11, 8), %xmm1
	movsd   (%r15, %r11, 8), %xmm2
	mulsd   %xmm2, %xmm1
	addsd   %xmm1, %xmm0

	addq    $1, %r11
	decl    %ecx
	jmp     .Ltail_loop

.Ldot_end:
	# ymm0 has the sum as 4 doubles. We need to sum them into one.
	# Sum ymm0: extract high 128 bits, add to low 128 bits, then sum 4 doubles.

	# xmm1 = high 128 bits of ymm0
	vmovhpd %ymm0, %xmm1
	# xmm0 = low 128 bits of ymm0
	vaddpd  %xmm1, %xmm0, %xmm0
	# Now xmm0 = [s0, s1] where s0 = vec0+scalar+vec2, s1 = vec1+vec3

	# Sum these two:
	movhlps %xmm0, %xmm1
	addpd   %xmm1, %xmm0
	# xmm0[0] is the final sum.

	# Store to tmp[i]
	# tmp is in %r9
	movsd   %xmm0, (%r9, %r10, 8)

	addq    $1, %r10
	jmp     .Lstep1_loop

.Lstep1_done:
	# Step 2: compute y = A^T * tmp
	# y[j] = sum over i of A[i*n + j] * tmp[i]

	xorl    %r10d, %r10d    # r10 = j = 0

.Lstep2_loop:
	cmpq    %r13, %r10
	jge     .Ldone

	# y[j] = 0
	# Zero accumulator
	vpxor   %ymm0, %ymm0, %ymm0

	# For i from 0 to m-1:
	#   y[j] += A[i*n + j] * tmp[i]

	xorl    %r11d, %r11d    # r11 = i = 0
.Lstep2_inner:
	cmpq    %r12, %r11
	jge     .Lstep2_inner_done

	# A[i*n + j] is at A + (i*n + j) * 8
	# tmp[i] is at tmp + i * 8

	# Compute address of A[i*n + j]
	# = A + (i*n + j) * 8
	# = A + i*n*8 + j*8

	# We'll compute i*n*8 and add j*8
	movq    %r11, %rax
	imulq   %r13, %rax
	shlq    $3, %rax
	addq    %r14, %rax          # rax = &A[i*n]
	# Now add j*8
	shlq    $3, %r10
	lea     (%rax, %r10), %rdx  # rdx = &A[i*n + j]

	# Load A[i*n + j] and tmp[i]
	movsd   (%rdx), %xmm1
	movsd   (%r9, %r11, 8), %xmm2
	mulsd   %xmm2, %xmm1
	addsd   %xmm1, %xmm0

	addq    $1, %r11
	jmp     .Lstep2_inner

.Lstep2_inner_done:
	# Store y[j] = xmm0[0]
	movsd   %xmm0, (%rbx, %r10, 8)

	addq    $1, %r10
	jmp     .Lstep2_loop

.Ldone:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

.size atax, .-atax
