	.text
	.globl jacobi1d
	.type jacobi1d, @function

	.section .rodata
.Lconst3:
	.long 1065353216
	.long 1065353216
	.long 1065353216
	.long 1065353216
	.section .text

jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Convert to half-steps
	shlq $1, %rdi

	# Load 3.0 broadcast into ymm2
	vbroadcastsd .Lconst3(%rip), %xmm2
	vbroadcastsd .Lconst3(%rip), %ymm2

	# rax = 1 (start index)
	movq $1, %rax
	# r9 = n - 1 (end of interior)
	leaq -1(%rsi), %r9
	# r8 = 1 + ((n - 2) & -4)
	leaq -2(%rsi), %r8
	andq $-4, %r8
	addq $1, %r8

.Lhalf_step:
	cmpq $0, %rdi
	je .Ldone

	# Vector part: i from rax while i < r8
	cmpq %r8, %rax
	jge .Lscalar

.Lvec:
	# Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
	# Address of src[i-1] = src + 8*(i-1)
	leaq -8(%rdx, %rax, 8), %r10
	vmovupd (%r10), %ymm0
	vmovupd 8(%r10), %ymm1
	vmovupd 16(%r10), %ymm3
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vdivpd %ymm2, %ymm0, %ymm0
	# Store to dst + 8*i
	vmovupd %ymm0, (%rcx, %rax, 8)
	addq $4, %rax
	cmpq %r8, %rax
	jl .Lvec

.Lscalar:
	# Scalar part: i from rax while i < r9
	cmpq %r9, %rax
	jge .Lswap

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
	leaq -8(%rdx, %rax, 8), %r10
	vmovsd (%r10), %xmm0
	vmovsd 8(%r10), %xmm1
	vmovsd 16(%r10), %xmm3
	vaddsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm3, %xmm0, %xmm0
	vdivsd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%rcx, %rax, 8)
	addq $1, %rax
	cmpq %r9, %rax
	jl .Lscalar_loop

.Lswap:
	# Swap rdx and rcx
	xchg %rdx, %rcx
	# Reset rax for next half-step
	movq $1, %rax
	decq %rdi
	jmp .Lhalf_step

.Ldone:
	vzeroupper
	ret

	.size jacobi1d, .-jacobi1d
