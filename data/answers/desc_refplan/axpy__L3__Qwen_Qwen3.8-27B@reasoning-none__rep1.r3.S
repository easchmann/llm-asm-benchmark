	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a
	# Set up vector loop bound: rax = n rounded down to multiple of 4
	movq    %rdi, %rax
	andq    $-4, %rax

	# rcx = 0, element index
	xorl    %ecx, %ecx

	# Broadcast a to all four lanes of ymm0
	vbroadcastsd  %xmm0, %ymm0

	# Vector loop: process 4 doubles at a time
	# Loop: while rcx < rax
.Lvector_loop:
	cmpq    %rcx, %rax
	je      .Lscalar_start

	movq    %rcx, %r8
	shlq    $3, %r8              # r8 = 8 * rcx (byte offset)

	# Load x[rcx..rcx+3]
	vmovupd (%rsi, %r8, 1), %ymm1
	# Multiply by a (ymm0)
	vmulpd  %ymm0, %ymm1, %ymm1
	# Load y[rcx..rcx+3]
	vmovupd (%rdx, %r8, 1), %ymm0
	# Add
	vaddpd  %ymm1, %ymm0, %ymm0
	# Store back to y[rcx..rcx+3]
	vmovupd %ymm0, (%rdx, %r8, 1)

	addq    $4, %rcx
	jmp     .Lvector_loop

.Lscalar_start:
	# Scalar loop: process remaining elements one at a time
	# rcx is at the end of the vector part, continue until rcx == rdi (n)
.Lscalar_loop:
	cmpq    %rcx, %rdi
	je      .Ldone

	movq    %rcx, %r8
	shlq    $3, %r8              # r8 = 8 * rcx

	# Load x[rcx]
	vmovsd  (%rsi, %r8, 1), %xmm1
	# Multiply by a (low lane of ymm0 still holds a)
	vmulsd  %xmm0, %xmm1, %xmm1
	# Load y[rcx]
	vmovsd  (%rdx, %r8, 1), %xmm2
	# Add
	vaddsd  %xmm1, %xmm2, %xmm2
	# Store back to y[rcx]
	vmovsd  %xmm2, (%rdx, %r8, 1)

	addq    $1, %rcx
	jmp     .Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
