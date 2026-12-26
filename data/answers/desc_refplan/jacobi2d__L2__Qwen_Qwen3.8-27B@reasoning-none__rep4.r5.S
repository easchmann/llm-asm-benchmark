# void jacobi2d(long tsteps, long n, double *A, double *B)
# tsteps in rdi, n in rsi, A in rdx, B in rcx
# System V AMD64, AT&T syntax

.text
.globl jacobi2d
.type jacobi2d, @function

# 0.2 as double
.const
.Lconst_0_2:
	.quad 0x3FC999999999999A   # 0.2 in double precision

jacobi2d:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	subq    $8, %rsp            # keep 16-byte alignment (rsp was 16-aligned on entry; after 7 pushes it's misaligned by 8)

	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	# Save long-lived values in callee-saved registers
	movq    %rdx, %r13          # r13 = current src base (A initially)
	movq    %rcx, %r14          # r14 = current dst base (B initially)
	movq    %rsi, %r12          # r12 = n
	movq    %rdi, %r15          # r15 = tsteps (will become half-steps = 2*tsteps)
	leaq    (%rdi,%rdi), %r15   # r15 = 2 * tsteps

	# Row stride in bytes = n * 8
	movq    %r12, %r10
	shlq    $3, %r10             # r10 = n * 8

	# Row bound: n - 1
	movq    %r12, %r11
	decq    %r11                 # r11 = n - 1

	# Vector end: we process columns in groups of 4 starting at j=1.
	# The vector loop handles j while (n-1 - j) >= 4, i.e., j <= n-5.
	# We don't need a precomputed vec_end; we check conditionally inside the loop.

	# Broadcast 0.2 into ymm15
	vmovsd  .Lconst_0_2(%rip), %xmm0
	vbroadcastsd %xmm0, %ymm15

	# Half-step loop
.half_step_loop:
	testq   %r15, %r15
	jle     .Ldone_all

	# For this half-step, process all interior rows
	# Row i from 1 to n-2 inclusive (i < n-1 = r11)
	movq    $1, %r8              # r8 = i (row index)

.row_loop:
	cmpq    %r11, %r8
	jge     .Lswap_and_next_step  # i >= n-1, done with rows

	# Compute pointers for row i
	# src row i: r13 + i * stride
	movq    %r8, %rdx
	imulq   %r10, %rdx           # rdx = i * stride
	movq    %rdx, %rax
	addq    %r13, %rax           # rax = src row i pointer
	movq    %rax, %r9
	subq    %r10, %r9            # r9 = src row i-1 pointer
	movq    %rax, %rdi
	addq    %r10, %rdi           # rdi = src row i+1 pointer
	# dst row i: r14 + i * stride
	movq    %r8, %rdx
	imulq   %r10, %rdx
	addq    %r14, %rdx           # rdx = dst row i pointer (we'll use it as rcx)
	movq    %rdx, %rcx           # rcx = dst row i pointer

	# Column loop: j from 1 to n-2 inclusive
	movq    $1, %rsi             # rsi = j

.col_loop:
	cmpq    %r11, %rsi
	jge     .Ladvance_row

	# Vector part: process 4 doubles at a time if possible
	# Check if we can process 4 starting at rsi: need (n-1 - rsi) >= 4
	movq    %r11, %rdx
	subq    %rsi, %rdx           # rdx = (n-1) - j
	cmpq    $4, %rdx
	jl      .Lscalar_part

	# Vector iteration: load 5 groups, sum, scale, store
	# Byte offset = j * 8
	movq    %rsi, %rdx
	shlq    $3, %rdx             # rdx = j * 8 (byte offset)

	# center = [rax + off]
	vmovupd (%rax,%rdx), %ymm0
	# left = [rax + off - 8]
	vmovupd -8(%rax,%rdx), %ymm1
	# right = [rax + off + 8]
	vmovupd 8(%rax,%rdx), %ymm2
	# top = [r9 + off]
	vmovupd (%r9,%rdx), %ymm1
	# Wait, I overwrote ymm1. Let me redo with proper register usage.
	# I need 5 loads. Let me use ymm0-ymm4 as temps.
	# Actually I can reuse: sum into ymm0.
	# center
	vmovupd (%rax,%rdx), %ymm0
	# add left
	vmovupd -8(%rax,%rdx), %ymm1
	vaddpd  %ymm1, %ymm0
	# add right
	vmovupd 8(%rax,%rdx), %ymm1
	vaddpd  %ymm1, %ymm0
	# add top (row i-1)
	vmovupd (%r9,%rdx), %ymm1
	vaddpd  %ymm1, %ymm0
	# add bottom (row i+1)
	vmovupd (%rdi,%rdx), %ymm1
	vaddpd  %ymm1, %ymm0
	# multiply by 0.2
	vmulpd  %ymm15, %ymm0
	# store to dst
	vmovupd %ymm0, (%rcx,%rdx)

	# Advance j by 4
	addq    $4, %rsi
	jmp     .col_loop

.Lscalar_part:
	# Scalar: compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
	# Byte offset = j * 8
	movq    %rsi, %rdx
	shlq    $3, %rdx             # rdx = j * 8

	vmovsd  (%rax,%rdx), %xmm0       # center
	vmovsd  -8(%rax,%rdx), %xmm1     # left
	vaddsd  %xmm1, %xmm0
	vmovsd  8(%rax,%rdx), %xmm1      # right
	vaddsd  %xmm1, %xmm0
	vmovsd  (%r9,%rdx), %xmm1        # top
	vaddsd  %xmm1, %xmm0
	vmovsd  (%rdi,%rdx), %xmm1       # bottom
	vaddsd  %xmm1, %xmm0
	vmulsd  .Lconst_0_2(%rip), %xmm0
	vmovsd  %xmm0, (%rcx,%rdx)

	# Advance j by 1
	incq    %rsi
	jmp     .col_loop

.Ladvance_row:
	# Next row
	incq    %r8
	jmp     .row_loop

.Lswap_and_next_step:
	# Swap src and dst
	movq    %r13, %rdx
	movq    %r14, %r13
	movq    %rdx, %r14

	# Decrement half-step count
	decq    %r15
	jmp     .half_step_loop

.Ldone_all:
	vzeroupper
	addq    $8, %rsp
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

.size jacobi2d, .-jacobi2d
