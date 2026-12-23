	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	jacobi1d:
	push	rbp
	mov	rbp, rsp

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Half-steps = 2 * tsteps
	mov	rdi, rdi
	shlq	$1, rdi                # rdi = 2*tsteps (half-step counter)

	# rsi = n
	# Compute n-1
	movq	%rsi, %r9
	decq	%r9                     # r9 = n - 1

	# r8 = end of vector part: 1 + ((n - 2) & -4)
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r8               # r8 = 1 + ((n-2) & -4)

	# Broadcast 3.0 into ymm2
	vmovapd	.L30, %ymm2

.Lhalf_loop:
	# src = rdx, dst = rcx
	# Vector part: i from 1 while i < r8, step 4
	movq	$1, %rax                 # rax = i
	cmpq	%r8, %rax
	jge	.Lscalar_part

.Lvec_loop:
	# load src[i-1..i+2]: [rdx + 8*rax - 8]
	vmovupd	-8(8*%rax, %rdx), %ymm0
	# load src[i..i+3]: [rdx + 8*rax]
	vmovupd	8*(%rax, %rdx), %ymm1
	vaddpd	%ymm1, %ymm0
	# load src[i+1..i+4]: [rdx + 8*rax + 8]
	vmovupd	8(8*%rax, %rdx), %ymm1
	vaddpd	%ymm1, %ymm0
	vdivpd	%ymm2, %ymm0
	# store dst[i..i+3]
	vmovupd	8*(%rax, %rcx), %ymm0

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvec_loop

.Lscalar_part:
	cmpq	%r9, %rax
	je	.Lswap

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	vmovsd	-8(8*%rax, %rdx), %xmm0
	vmovsd	8*(%rax, %rdx), %xmm1
	vaddsd	%xmm1, %xmm0
	vmovsd	8(8*%rax, %rdx), %xmm1
	vaddsd	%xmm1, %xmm0
	vdivsd	%xmm2, %xmm0
	vmovsd	%xmm0, 8*(%rax, %rcx)

	addq	$1, %rax
	cmpq	%r9, %rax
	jl	.Lscalar_loop

.Lswap:
	# Swap rdx and rcx
	xchgq	%rdx, %rcx

	decq	%rdi
	jg	.Lhalf_loop

	vzeroupper
	leave
	ret

	.data
.L30:
	.long	0x40080000, 0x40080000, 0x40080000, 0x40080000  # 3.0 as double, 4 times
