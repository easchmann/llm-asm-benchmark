	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align 4

# void jacobi1d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

jacobi1d:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdx, %r12      # r12 = A
	movq    %rcx, %r13      # r13 = B
	movq    %rsi, %r14      # r14 = n
	movq    %rdi, %r15      # r15 = tsteps

	# rbx = n - 2 (number of interior points)
	movq    %r14, %rbx
	subq    $2, %rbx

	# Set up 1/3 constant in ymm register
	# 1.0/3.0 = 0x3FD5555555555555
	movabs  $0x3FD5555555555555, %rax
	movq    %rax, %xmm0
	vbroadcastsd %xmm0, %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3, 1/3, 1/3, 1/3, 1/3]

	# Outer loop: tsteps times
.Louter:
	testq   %r15, %r15
	jle     .Lend

	# ===== First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 =====
	# Process in chunks of 8, then scalar remainder

	movq    $0, %r10        # r10 = offset (elements done in this sweep)
	movq    %rbx, %r11      # r11 = remaining

.Lfirst_vec:
	cmpq    $8, %r11
	jl      .Lfirst_scalar

	# left:  A + 8*r10
	# mid:   A + 8*(r10+1)
	# right: A + 8*(r10+2)
	leaq    (%r12,%r10,8), %rax       # &A[r10]
	leaq    8(%rax), %r9              # &A[r10+1]
	leaq    16(%rax), %r8             # &A[r10+2]

	vmovapd (%rax), %ymm1
	vmovapd (%r9), %ymm2
	vmovapd (%r8), %ymm3

	vaddpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm3, %ymm1, %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1

	# Store to B[r10+1 .. r10+8]
	leaq    8(%r13,%r10,8), %rax
	vmovapd %ymm1, (%rax)

	addq    $8, %r10
	subq    $8, %r11
	jmp     .Lfirst_vec

.Lfirst_scalar:
	testq   %r11, %r11
	jz      .Lfirst_done

.Lfirst_scalar_loop:
	# For index = r10 + 1:
	# B[r10+1] = (A[r10] + A[r10+1] + A[r10+2]) / 3
	leaq    (%r12,%r10,8), %rax       # &A[r10]
	leaq    8(%rax), %r9              # &A[r10+1]
	leaq    16(%rax), %r8             # &A[r10+2]
	leaq    8(%r13,%r10,8), %r9       # &B[r10+1]

	vmovsd  (%rax), %xmm1
	vaddsd  8(%rax), %xmm1, %xmm1
	vaddsd  16(%rax), %xmm1, %xmm1

	# Multiply by 1/3 (use scalar part of ymm0 or extract)
	# We'll just load the constant again for scalar
	vmovsd  0(%rax), %xmm2    # dummy, we need 1/3
	# Better: extract from ymm0
	vextractf12d $1, %ymm0, %xmm3
	vextractf12d $0, %ymm0, %xmm3
	# Actually, let's just use the fact that xmm0 has 1/3 in lane 0
	# But we overwrote xmm0? No, ymm0 is separate. Let me just use a known scalar 1/3.
	# Simpler: store 1/3 to stack and load it
	# Or: just use vdivsd with 3.0
	# Even simpler: (a+b+c)/3 = (a+b+c) * (1/3)
	# Let me just multiply by 1/3. I'll load it from a known location.
	# For now, let me just do the division approach:
	# Actually the cleanest: since we have ymm0, let me extract scalar 1/3

	# Let me just use: the lower 64 bits of ymm0 is 1/3
	# vpermilpd won't help easily. Let me just reload the constant.
	movabs  $0x3FD5555555555555, %rax
	vmovq   %rax, %xmm3
	vmulpd  %xmm3, %xmm1, %xmm1
	# Wait, vmulpd on xmm multiplies both lanes, but we only care about lane 0
	# Actually for scalar double, use vmulsd
	# Let me be precise:
	# We have xmm1 with the sum in lane 0
	# We need to multiply by 1/3

	# Let me just do it properly with scalar multiply
	# Reload 1/3 as scalar
	movabs  $0x3FD5555555555555, %rax
	vmovsd  %rax, %xmm3
	vmulpd  %xmm3, %xmm1, %xmm1   # multiplies both lanes, but we only store lane 0
	# This is fine since we only store the lower double

	vmovsd  %xmm1, (%r9)

	addq    $1, %r10
	decq    %r11
	jnz     .Lfirst_scalar_loop

.Lfirst_done:

	# ===== Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 =====
	movq    $0, %r10
	movq    %rbx, %r11

.Lsecond_vec:
	cmpq    $8, %r11
	jl      .Lsecond_scalar

	# left:  B + 8*r10
	# mid:   B + 8*(r10+1)
	# right: B + 8*(r10+2)
	leaq    (%r13,%r10,8), %rax
	leaq    8(%rax), %r9
	leaq    16(%rax), %r8

	vmovapd (%rax), %ymm1
	vmovapd (%r9), %ymm2
	vmovapd (%r8), %ymm3

	vaddpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm3, %ymm1, %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1

	# Store to A[r10+1 .. r10+8]
	leaq    8(%r12,%r10,8), %rax
	vmovapd %ymm1, (%rax)

	addq    $8, %r10
	subq    $8, %r11
	jmp     .Lsecond_vec

.Lsecond_scalar:
	testq   %r11, %r11
	jz      .Lsecond_done

.Lsecond_scalar_loop:
	# For index = r10 + 1:
	# A[r10+1] = (B[r10] + B[r10+1] + B[r10+2]) / 3
	leaq    (%r13,%r10,8), %rax
	leaq    8(%rax), %r9
	leaq    16(%rax), %r8
	leaq    8(%r12,%r10,8), %r9    # &A[r10+1]  (overwrites r9, that's ok)

	vmovsd  (%rax), %xmm1
	vaddsd  8(%rax), %xmm1, %xmm1
	vaddsd  16(%rax), %xmm1, %xmm1

	movabs  $0x3FD5555555555555, %rax
	vmovsd  %rax, %xmm3
	vmulpd  %xmm3, %xmm1, %xmm1

	vmovsd  %xmm1, (%r9)

	addq    $1, %r10
	decq    %r11
	jnz     .Lsecond_scalar_loop

.Lsecond_done:

	decq    %r15
	jmp     .Louter

.Lend:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size jacobi1d, .-jacobi1d
