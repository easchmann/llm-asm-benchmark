	.text
	.globl bicg
	.type bicg, @function

bicg:
	# System V AMD64 ABI arguments:
	# %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, [rsp+8] = r
	# A is n x m, row-major: A[i][j] = A[i*m + j]
	# s: m doubles (output), p: m doubles (input)
	# q: n doubles (output), r: n doubles (input)

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Save r pointer (stack argument) to callee-saved register
	# r is at [rsp + 8] originally. After 6 pushes, that's [rsp + 48 + 8] = [rsp + 56]
	movq    56(%rsp), %r11       # r pointer (volatile, but we only use it in controlled way)

	movq    %rdi, %rbx           # rbx = m
	movq    %rsi, %r12           # r12 = n (outer loop counter)
	movq    %rdx, %r13           # r13 = A base
	movq    %rcx, %r14           # r14 = s base
	movq    %r8,  %r15           # r15 = q base

	# Zero out s: m doubles
	vpxor   %xmm0, %xmm0, %xmm0
	movq    %r14, %rax           # rax = s
	movq    %rbx, %rcx           # rcx = m

.Lzero:
	testq   %rcx, %rcx
	je      .Lzero_done
	cmpq    $8, %rcx
	jb      .Lzero_tail
	vmovupd %xmm0, 0(%rax)
	vmovupd %xmm0, 16(%rax)
	vmovupd %xmm0, 32(%rax)
	vmovupd %xmm0, 48(%rax)
	addq    $64, %rax
	subq    $8, %rcx
	jmp     .Lzero

.Lzero_tail:
	cmpq    $4, %rcx
	jb      .Lzero_tail2
	vmovupd %xmm0, 0(%rax)
	vmovupd %xmm0, 16(%rax)
	addq    $32, %rax
	subq    $4, %rcx
	jmp     .Lzero

.Lzero_tail2:
	testq   %rcx, %rcx
	je      .Lzero_done
	cmpq    $2, %rcx
	jb      .Lzero_one
	movsd   %xmm0, 0(%rax)
	movsd   %xmm0, 8(%rax)
	jmp     .Lzero_done
.Lzero_one:
	movsd   %xmm0, 0(%rax)
.Lzero_done:

	# Outer loop: for i in 0..n-1
	# A_row = r13 (advances by m*8 each iteration)
	# q_ptr = r15 (advances by 8 each iteration)
	# r_i loaded from r pointer each iteration

.Louter:
	testq   %r12, %r12
	jle     .Ldone

	# Load r[i]
	movsd   0(%r11), %xmm1       # xmm1 = r[i]

	# Set up inner loop pointers
	movq    %r13, %rax           # rax = A[i]
	movq    %r14, %rcx           # rcx = s
	movq    %r9,  %r8            # r8 = p

	# Scalar accumulator for q[i]
	vxorpd  %xmm0, %xmm0, %xmm0  # xmm0 = 0.0

	# Inner loop: process j from 0 to m-1
	# Process 4 doubles at a time with AVX

	movq    %rbx, %r10           # r10 = m (inner loop counter)

.Linner:
	testq   %r10, %r10
	je      .Linner_done

	# Process up to 4 doubles
	cmpq    $4, %r10
	jb      .Linner_scalar

	# Vector path: process 4 doubles
	# Load A[i][j..j+3]
	vmovupd 0(%rax), %ymm2
	# Load p[j..j+3]
	vmovupd 0(%r8), %ymm3
	# Multiply
	vmulpd  %ymm3, %ymm2, %ymm4   # ymm4 = A * p

	# Reduce ymm4 to scalar and add to xmm0
	# ymm4 = [a0, a1, a2, a3]
	# Sum = a0 + a1 + a2 + a3
	vextractf128 $1, %ymm4, %xmm5  # xmm5 = [a2, a3]
	vextractf128 $0, %ymm4, %xmm6  # xmm6 = [a0, a1]
	vaddpd  %xmm6, %xmm5, %xmm7    # xmm7 = [a0+a2, a1+a3]
	# Reduce xmm7: [x, y] -> x+y
	vpermilpd $1, %xmm7, %xmm9      # xmm9 = [a1+a3, a0+a2]
	vaddpd  %xmm9, %xmm7, %xmm10   # xmm10 = [2*(a0+a2), 2*(a1+a3)]
	# Hmm, that's wrong. Let me use a different reduction.
	# Better: extract both halves and add
	vextractf128 $0, %ymm7, %xmm8  # xmm8 = [a0+a2, a1+a3]
	vpermilpd $1, %xmm8, %xmm11    # xmm11 = [a1+a3, a0+a2]
	vaddpd  %xmm11, %xmm8, %xmm12  # xmm12 = [2*(a0+a2), 2*(a1+a3)]
	# Still wrong. Let me just do it correctly:
	# Use vshufpd to swap and add
	vshufpd $0x1, %xmm8, %xmm8, %xmm13  # xmm13 = [a1+a3, a1+a3, a0+a2, a0+a2]? No.
	# Let me use a simpler approach:
	# xmm8 = [x, y] where x = a0+a2, y = a1+a3
	# We want x + y
	# Unpack high:
	vunpckhpd %xmm8, %xmm8, %xmm14  # xmm14 = [y, y]
	vaddpd  %xmm14, %xmm8, %xmm15   # xmm15 = [x+y, y+y]
	# Low element is the sum
	vaddsd  %xmm15, %xmm0, %xmm0   # xmm0 += (x+y)

	# Update s[j..j+3] += r[i] * A[i][j..j+3]
	# We have ymm2 = A[i][j..j+3], xmm1 = r[i]
	vbroadcastsd %xmm1, %ymm5         # ymm5 = [r, r, r, r]
	vmulpd  %ymm2, %ymm5, %ymm6       # ymm6 = r * A
	# Load s[j..j+3]
	vmovupd 0(%rcx), %ymm7
	vaddpd  %ymm6, %ymm7, %ymm7       # s += r*A
	# Store back
	vmovupd %ymm7, 0(%rcx)

	# Advance pointers
	addq    $32, %rax                 # A row
	addq    $32, %rcx                 # s
	addq    $32, %r8                  # p
	subq    $4, %r10                  # m counter
	jmp     .Linner

.Linner_scalar:
	# Handle remaining 1, 2, or 3 doubles
	cmpq    $2, %r10
	jb      .Linner_one

	# Process 2 doubles (SSE)
	movupd  0(%rax), %xmm2
	movupd  0(%r8),  %xmm3
	vmulpd  %xmm3, %xmm2, %xmm4
	# Reduce xmm4: [a, b] -> a+b
	vunpckhpd %xmm4, %xmm4, %xmm5    # xmm5 = [b, b]
	vaddpd  %xmm5, %xmm4, %xmm6       # xmm6 = [a+b, b+b]
	vaddsd  %xmm6, %xmm0, %xmm0

	# Update s[0..1] += r[i] * A[0..1]
	# Load s[0..1]
	movupd  0(%rcx), %xmm7
	# Compute r * A for both elements
	vbroadcastsd %xmm1, %xmm8
	vmulpd  %xmm2, %xmm8, %xmm8       # [r*a, r*b]
	vaddpd  %xmm8, %xmm7, %xmm7
	vmovupd %xmm7, 0(%rcx)

	# Advance pointers by 2
	addq    $16, %rax
	addq    $16, %rcx
	addq    $16, %r8
	subq    $2, %r10
	jmp     .Linner_done

.Linner_one:
	# Scalar: process 1 double
	movsd   0(%rax), %xmm2
	movsd   0(%r8),  %xmm3
	vmulsd  %xmm3, %xmm2, %xmm4
	vaddsd  %xmm4, %xmm0, %xmm0

	# s[0] += r[i] * A[0]
	vmulsd  %xmm1, %xmm2, %xmm2
	movsd   0(%rcx), %xmm2
	addsd   %xmm2, 0(%rcx), %xmm2
	movsd   %xmm2, 0(%rcx)

	addq    $8, %rax
	addq    $8, %rcx
	addq    $8, %r8
	subq    $1, %r10

.Linner_done:
	# Store q[i]
	movsd   %xmm0, 0(%r15)

	# Advance outer loop pointers
	movq    %rbx, %rax
	imulq   $8, %rax
	addq    %rax, %r13               # A base += m*8
	addq    $8, %r15                 # q += 8
	addq    $8, %r11                 # r += 8
	subq    $1, %r12                 # i += 1
	jmp     .Louter

.Ldone:
	vzeroupper

	# Restore callee-saved registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size bicg, .-bicg
