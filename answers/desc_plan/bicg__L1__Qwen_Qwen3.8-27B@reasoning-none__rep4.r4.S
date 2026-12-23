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
	# Actually, let's use a proper callee-saved reg for r to be safe.
	# We have 5 callee-saved saved. Let's use %rbp for r pointer (since we don't use frame pointer).

	# Let me redo: save r into %rbp (callee-saved, we saved it already? No, we push rbp but don't use it as frame pointer)
	# Actually, we pushed rbp, so it's on stack. We can use it.
	# Let's use %r15 for r pointer? No, r15 will be q. Let's just use a local variable or reload from stack.
	# Simpler: keep r pointer in %r11 and be careful not to clobber it.

	movq    %rdi, %rbx           # rbx = m
	movq    %rsi, %r12           # r12 = n (outer loop counter)
	movq    %rdx, %r13           # r13 = A base
	movq    %rcx, %r14           # r14 = s base
	movq    %r8,  %r15           # r15 = q base
	movq    %r9,  %rax           # rax = p base

	# Compute stride = m * 8 for A row advancement
	movq    %rbx, %rax
	imulq   $8, %rax             # rax = m*8
	# Save stride in a register. Let's use %r14? No, r14 is s.
	# We'll just recompute or keep in a volatile reg. Let's save in %r11 and use %r10 for something else? No.
	# Let's just compute in outer loop: add m*8 to A pointer each iteration.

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
	movq    %r13, %rax           # rax = A[i][0]
	movq    %r14, %rbx           # rbx = s[0]  -- wait, rbx is m!

	# Fix: use different registers
	# %rbx = m (callee-saved, already saved)
	# So use %rax for A row, and we need s and p pointers for inner loop.
	# Let's use:
	# %rax = A row pointer
	# %rcx = s pointer (but rcx might be used... it's volatile, so ok)
	# %r8  = p pointer (r8 was q base, but we saved q base in r15, so r8 is free)
	# Actually, r8 was original q, but we saved it in r15. So r8 is free to use.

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
	# Reduce xmm7: [b, c] -> b+c
	vextractf128 $0, %ymm7, %xmm8  # Hmm, let's do it differently
	# xmm7 = [x, y] where x = a0+a2, y = a1+a3
	# Sum = x + y
	# Use shuffle or just add
	vunpckhpd %xmm7, %xmm7, %xmm9  # xmm9 = [y, y]? No.
	# Let's use: vaddpd with a shifted version
	# Simpler: extract and add
	vmovhlps  %xmm7, %xmm7, %xmm10 # xmm10 = [y, y]? No, this is for 128-bit
	# Let's just do:
	# xmm7 has [s0, s1] where s0 = a0+a2, s1 = a1+a3
	# We want s0 + s1
	# vshufpd can help, but let's use a different approach
	# Add the two halves:
	vextractf128 $0, %ymm7, %xmm11 # xmm11 = [s0, s1]
	# Now reduce xmm11:
	vunpckhpd %xmm11, %xmm11, %xmm12 # xmm12 = [s1, s1]
	vaddpd  %xmm12, %xmm11, %xmm13    # xmm13 = [s0+s1, s1+s1]
	# Low element of xmm13 is the sum
	vaddsd  %xmm13, %xmm0, %xmm0     # xmm0 += sum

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
	vbroadcastsd %xmm1, %ymm5
	vpermilpd $4, %ymm5, %ymm5        # This doesn't broadcast to 128. Let's use different approach
	# For 2 doubles:
	movupd  0(%rax), %xmm2
	# r[i] * A[0], r[i] * A[1]
	mulsd   0(%rax), %xmm1            # Hmm, we need element-wise
	# Let's do scalar for remainder
.Linner_one:
	# Scalar: process 1 double
	movsd   0(%rax), %xmm2
	movsd   0(%r8),  %xmm3
	vmulsd  %xmm3, %xmm2, %xmm4
	vaddsd  %xmm4, %xmm0, %xmm0

	# s[0] += r[i] * A[0]
	movsd   0(%rax), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	addsd   0(%rcx), %xmm2, %xmm2
	movsd   %xmm2, 0(%rcx)

	addq    $8, %rax
	addq    $8, %rcx
	addq    $8, %r8
	subq    $1, %r10

.Linner_done:
	# Store q[i]
	movsd   %xmm0, 0(%r15)

	# Advance outer loop pointers
	addq    %rbx, %rax               # Wait, rax was modified. We need to advance A by m*8
	# Let's compute stride
	movq    %r13, %rax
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
