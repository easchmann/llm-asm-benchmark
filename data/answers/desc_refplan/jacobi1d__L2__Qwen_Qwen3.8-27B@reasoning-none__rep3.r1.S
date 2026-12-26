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
	vmovdqu ymm2, .Lconst3(%rip)

	# rax = 1 (start index)
	movq $1, %rax
	# r9 = n - 1 (end of interior, exclusive-ish)
	subq $1, %rsi
	movq %rsi, %r9
	# r8 = 1 + ((n - 2) & -4)  i.e., last index where vector of 4 fits starting at i
	# n-2 = r9 - 1
	leaq -1(%r9), %r8
	andq -4, %r8
	addq $1, %r8

.Lhalf_step:
	cmpq $0, %rdi
	je .Ldone

	# Vector part: i from 1 while i < r8
	movq %rax, %rbx  # rbx = i for vector loop
	cmpq %r8, %rbx
	jge .Lscalar

.Lvec:
	# Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
	# Address of src[i-1] = src + 8*(i-1) = src + 8*i - 8
	leaq -8(%rdx, %rbx, 8), %r10
	vmovupd ymm0, (%r10)
	vmovupd ymm1, 8(%r10)
	vmovupd ymm3, 16(%r10)
	vaddpd ymm1, ymm0, ymm0
	vaddpd ymm3, ymm0, ymm0
	vdivpd ymm2, ymm0, ymm0
	# Store to dst + 8*i
	vmovupd (%rcx, %rbx, 8), ymm0
	addq $4, %rbx
	cmpq %r8, %rbx
	jl .Lvec

.Lscalar:
	# Scalar part: i from rax (which is either 1 or r8) while i < r9
	movq %rax, %rbx
	cmpq %r9, %rbx
	jge .Lswap

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
	leaq -8(%rdx, %rbx, 8), %r10
	vmovsd xmm0, (%r10)
	vmovsd xmm1, 8(%r10)
	vmovsd xmm3, 16(%r10)
	vaddsd xmm1, xmm0, xmm0
	vaddsd xmm3, xmm0, xmm0
	vdivsd ymm2, xmm0, xmm0
	vmovsd (%rcx, %rbx, 8), xmm0
	addq $1, %rbx
	cmpq %r9, %rbx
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
