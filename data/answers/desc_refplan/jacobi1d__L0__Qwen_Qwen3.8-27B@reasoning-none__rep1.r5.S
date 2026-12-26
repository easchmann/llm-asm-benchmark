	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# We will use rdi as the half-step counter (2 * tsteps)
	# rsi is n, rdx is A (source), rcx is B (destination) initially

	# Half-steps = 2 * tsteps
	shlq	$1, %rdi

	# Compute n-1 into r9
	movq	%rsi, %r9
	decq	%r9                     # r9 = n - 1

	# r8 = end of vector part: 1 + ((n - 2) & -4)
	movq	%rsi, %rax
	subq	$2, %rax                 # rax = n - 2
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r8               # r8 = end of vector part

	# Broadcast 3.0 into ymm2
	vmovapd	.L3.0, %ymm2

.Lhalf_loop:
	# Vector part
	movq	$1, %rax                 # i = 1
	cmpq	%r8, %rax
	jge	.Lscalar_part

.Lvec_loop:
	# We process indices i, i+1, i+2, i+3
	# Base address for src: rdx
	# Load src[i-1..i+2] into ymm0
	lea	(%rdx, %rax, 8), %r10
	decq	%r10                     # r10 = rdx + 8*(i-1)
	vmovupd	(%r10), %ymm0

	# Load src[i..i+3] into ymm1
	lea	(%rdx, %rax, 8), %r11
	vmovupd	(%r11), %ymm1

	# Load src[i+1..i+4] into ymm3
	incq	%rax
	lea	(%rdx, %rax, 8), %r11
	vmovupd	(%r11), %ymm3
	decq	%rax                     # Restore i

	# Sum: ymm0 = ymm0 + ymm1 + ymm3
	vaddpd	%ymm1, %ymm0, %ymm0    # ymm0 = src[i-1..] + src[i..]
	vaddpd	%ymm3, %ymm0, %ymm0    # ymm0 = sum

	# Divide by 3.0 (in ymm2)
	vdivpd	%ymm2, %ymm0, %ymm0

	# Store to dst[i..i+3]
	lea	(%rcx, %rax, 8), %r11
	vmovupd	%ymm0, (%r11)

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvec_loop

.Lscalar_part:
	# Now rax holds the next index to process, or r8 if vector loop finished naturally.
	# If vector loop didn't run, rax is 1.
	cmpq	%r9, %rax
	jge	.Lswap

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	# i is in rax

	# Load src[i-1]
	decq	%rax                     # rax = i-1
	lea	(%rdx, %rax, 8), %r10
	vmovsd	(%r10), %xmm0
	incq	%rax                     # rax = i

	# Load src[i]
	lea	(%rdx, %rax, 8), %r11
	vmovsd	(%r11), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1    # xmm1 = src[i-1] + src[i]

	# Load src[i+1]
	incq	%rax                     # rax = i+1
	lea	(%rdx, %rax, 8), %r11
	vmovsd	(%r11), %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0    # xmm0 = sum

	# Divide by 3.0
	vdivsd	%xmm2, %xmm0, %xmm0

	# Store to dst[i]
	decq	%rax                     # rax = i
	lea	(%rcx, %rax, 8), %r11
	vmovsd	%xmm0, (%r11)

	addq	$1, %rax                 # rax = i+1
	cmpq	%r9, %rax                # compare i+1 with n-1
	jl	.Lscalar_loop              # if i+1 < n-1, continue

.Lswap:
	# Swap src and dst
	xchgq	%rdx, %rcx

	decq	%rdi
	jg	.Lhalf_loop

	vzeroupper
	ret

	.size	jacobi1d, . - jacobi1d

	.section	.rodata
	.align 32
.L3.0:
	.long	0x00000000, 0x40080000, 0x00000000, 0x40080000
	.long	0x00000000, 0x40080000, 0x00000000, 0x40080000

	.section	.note.GNU-stack, "", @progbits
