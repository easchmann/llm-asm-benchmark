	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	jacobi1d:
	push	rbp
	mov	rsp, rbp

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Half-steps = 2 * tsteps
	shlq	$1, %rdi                # rdi = 2*tsteps (half-step counter)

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
	# load src[i-1..i+2]: address = rdx + 8*(i-1)
	movq	%rax, %rcx
	decq	%rcx
	lea	(%rdx, %rcx, 8), %r11    # r11 = src + 8*(i-1)
	vmovupd	(%r11), %ymm0

	# load src[i..i+3]: address = rdx + 8*i
	lea	(%rdx, %rax, 8), %r10    # r10 = src + 8*i
	vmovupd	(%r10), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1

	# load src[i+1..i+4]: address = rdx + 8*(i+1)
	movq	%rax, %rcx
	incq	%rcx
	lea	(%rdx, %rcx, 8), %r11    # r11 = src + 8*(i+1)
	vmovupd	(%r11), %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0

	vdivpd	%ymm2, %ymm0, %ymm0
	# store dst[i..i+3]: address = rcx + 8*i
	lea	(%rcx, %rax, 8), %r11
	vmovupd	%ymm0, (%r11)

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvec_loop

.Lscalar_part:
	cmpq	%r9, %rax
	je	.Lswap

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	# src[i-1]
	movq	%rax, %rcx
	decq	%rcx
	lea	(%rdx, %rcx, 8), %r11
	vmovsd	(%r11), %xmm0

	# src[i]
	lea	(%rdx, %rax, 8), %r10
	vmovsd	(%r10), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1

	# src[i+1]
	movq	%rax, %rcx
	incq	%rcx
	lea	(%rdx, %rcx, 8), %r11
	vmovsd	(%r11), %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0

	vdivsd	%xmm2, %xmm0, %xmm0
	# store to dst[i]
	lea	(%rcx, %rax, 8), %r11
	vmovsd	%xmm0, (%r11)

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
	.align 32
.L30:
	.long	0x40080000, 0x40080000, 0x40080000, 0x40080000  # 3.0 as double, 4 times
