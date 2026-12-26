	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a
	# Set up vector loop bound: rax = n rounded down to multiple of 4
	movq    rax, rdi
	andq    rax, $-4

	# rcx = 0, element index
	xorl    ecx, ecx

	# Broadcast a to all four lanes of ymm0
	vbroadcastsd  ymm0, xmm0

	# Vector loop: process 4 doubles at a time
	# Loop: while rcx < rax
.Lvector_loop:
	cmpq    rcx, rax
	je      .Lscalar_start

	movq    r8, rcx
	shlq    r8, $3              # r8 = 8 * rcx (byte offset)

	# Load x[rcx..rcx+3]
	vmovupd ymm1, (rsi, r8, 1)
	# Multiply by a (ymm0)
	vmulpd  ymm1, ymm0, ymm1
	# Load y[rcx..rcx+3]
	vmovupd ymm0, (rdx, r8, 1)
	# Add
	vaddpd  ymm0, ymm1, ymm0
	# Store back to y[rcx..rcx+3]
	vmovupd (rdx, r8, 1), ymm0

	addq    rcx, $4
	jmp     .Lvector_loop

.Lscalar_start:
	# Scalar loop: process remaining elements one at a time
	# rcx is at the end of the vector part, continue until rcx == rdi (n)
.Lscalar_loop:
	cmpq    rcx, rdi
	je      .Ldone

	movq    r8, rcx
	shlq    r8, $3              # r8 = 8 * rcx

	# Load x[rcx]
	vmovsd  xmm1, (rsi, r8, 1)
	# Multiply by a (low lane of ymm0 still holds a)
	vmulsd  xmm1, xmm0, xmm1
	# Load y[rcx]
	vmovsd  xmm2, (rdx, r8, 1)
	# Add
	vaddsd  xmm2, xmm1, xmm2
	# Store back to y[rcx]
	vmovsd  (rdx, r8, 1), xmm2

	addq    rcx, $1
	jmp     .Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
