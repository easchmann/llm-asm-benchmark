	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V x86-64:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y
	#   %xmm0 = a (scalar double)

	# Broadcast scalar a to all four lanes of YMM0
	vbroadcastsd %ymm0, %ymm0

	# Compute n_aligned = n & -4 (largest multiple of 4 <= n)
	movq    %rdi, %rax
	andq    $-4,  %rax

	# Vector loop: process 4 doubles per iteration
	# r8 = element index (0, 4, 8, ...)
	movq    $0, %r8

.Lvec_loop:
	cmpq    %rax, %r8
	jae     .Lscalar_start

	# Compute addresses: x_ptr = x + 8*r8, y_ptr = y + 8*r8
	lea     (%rsi, %r8, 8), %r10
	lea     (%rdx, %r8, 8), %r11

	# Load 4 doubles from x
	vmovupd 0(%r10), %ymm1
	# ymm1 = a * x[i..i+3]
	vmulpd  %ymm0, %ymm1, %ymm1
	# Load 4 doubles from y
	vmovupd 0(%r11), %ymm2
	# ymm2 = y[i..i+3] + a*x[i..i+3]
	vaddpd  %ymm1, %ymm2, %ymm2
	# Store result back to y
	vmovupd %ymm2, 0(%r11)

	# Advance index by 4
	addq    $4, %r8
	jmp     .Lvec_loop

.Lscalar_start:
	# Handle remaining 0 to 3 elements
	# r8 starts at rax (the aligned count), go up to rdi (n)
	movq    %rax, %r8

.Lscalar_loop:
	cmpq    %rdi, %r8
	jae     .Ldone

	# y[i] = y[i] + a * x[i]
	vmovsd  0(%rsi, %r8, 8), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vmovsd  0(%rdx, %r8, 8), %xmm2
	vaddsd  %xmm1, %xmm2, %xmm2
	vmovsd  %xmm2, 0(%rdx, %r8, 8)

	addq    $1, %r8
	jmp     .Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
