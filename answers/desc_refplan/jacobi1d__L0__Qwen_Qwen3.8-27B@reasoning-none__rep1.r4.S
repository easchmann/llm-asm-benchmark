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
	# But we need to handle the case where n-2 < 4 carefully.
	# Actually, the vector loop runs while i < r8.
	# The interior indices are 1 to n-2 (inclusive).
	# Number of interior elements = n - 2.
	# We want to process in chunks of 4 starting from index 1.
	# Let k = n - 2. We process floor(k/4) * 4 elements.
	# The last vector index i starts at 1 + (floor((k)/4)-1)*4? No.
	# Indices: 1, 2, ..., n-2.
	# Vector loads at i, i+1, i+2, i+3.
	# Condition: i+3 <= n-2  =>  i <= n-5.
	# Also i must be aligned? The plan says: r8 = 1 + ((n - 2) & -4).
	# Let's check: if n-2 = 10, r8 = 1 + (10 & -4) = 1 + 8 = 9.
	# Loop: i=1, 5, 9? No, i < 9, so i=1, 5. Next i=9 which is not < 9.
	# So it processes i=1 (indices 1-4) and i=5 (indices 5-8).
	# Indices 9, 10 are left for scalar.
	# This matches: floor(10/4) = 2 chunks.
	# If n-2 = 3, r8 = 1 + (3 & -4) = 1 + 0 = 1.
	# Loop: i=1, 1 < 1 is false. No vector part. Correct.
	# If n-2 = 4, r8 = 1 + (4 & -4) = 1 + 4 = 5.
	# Loop: i=1. 1 < 5 true. Process i=1 (indices 1-4). Next i=5. 5 < 5 false.
	# Correct.

	movq	%rsi, %rax
	subq	$2, %rax                 # rax = n - 2
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r8               # r8 = end of vector part

	# Broadcast 3.0 into ymm2
	# 3.0 in IEEE 754 double is 0x4008000000000000
	# We can load it from memory or construct it.
	# Constructing with vinserti128 etc is verbose. Loading from .rodata is fine.
	vmovapd	.L3.0, %ymm2

	# We need to ensure we don't go out of bounds.
	# r9 = n - 1. Interior is 1 to n-2.
	# Vector loop condition: i < r8.
	# Scalar loop condition: i < n-1 (i.e., i <= n-2).

	# r10 and r11 are scratch registers for addresses.
	# rdx = src, rcx = dst (initially A and B)

.Lhalf_loop:
	# Vector part
	movq	$1, %rax                 # i = 1
	cmpq	%r8, %rax
	jge	.Lscalar_part

.Lvec_loop:
	# We process indices i, i+1, i+2, i+3
	# Base address for src: rdx
	# Offset for src[i-1] is (i-1)*8
	# Offset for src[i] is i*8
	# Offset for src[i+1] is (i+1)*8

	# Load src[i-1..i+2] into ymm0
	# Address = rdx + 8*(i-1)
	lea	(%rdx, %rax, 8), %r10
	decq	%r10                     # r10 = rdx + 8*i - 8 = rdx + 8*(i-1)
	vmovupd	(%r10), %ymm0

	# Load src[i..i+3] into ymm1
	# Address = rdx + 8*i
	lea	(%rdx, %rax, 8), %r11
	vmovupd	(%r11), %ymm1

	# Load src[i+1..i+4] into ymm2? No, ymm2 holds 3.0.
	# Use ymm3 as temporary? Or overwrite ymm0/ymm1 carefully.
	# Let's use ymm0, ymm1, ymm3.
	# ymm0 = src[i-1..i+2]
	# ymm1 = src[i..i+3]
	# We need src[i+1..i+4].
	# Address = rdx + 8*(i+1)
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
	# Address = rcx + 8*i
	lea	(%rcx, %rax, 8), %r11
	vmovupd	%ymm0, (%r11)

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvec_loop

.Lscalar_part:
	# Now rax holds the next index to process, or r8 if vector loop finished naturally.
	# If vector loop didn't run, rax is 1.
	# We need to process from rax to n-2 (inclusive).
	# Condition: i < n-1 (which is r9)
	# Note: if n-2 < rax, the loop won't run.
	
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
	# We need address rcx + 8*i.
	# rax is currently i+1.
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

	.section	.rodata
	.align	32
	.L3.0:
	.long	0x00000000, 0x40080000, 0x00000000, 0x40080000, 0x00000000, 0x40080000, 0x00000000, 0x40080000
	# Alternatively, just one double broadcasted? No, ymm needs 4 doubles.
	# 3.0 is 0x4008000000000000.
	# In little endian: 00 00 00 00 00 00 08 40
	# So the long is 0x40080000 0x00000000
	# The sequence above is:
	# 0x00000000 0x40080000 => 0x4008000000000000 (Correct)
	# 0x00000000 0x40080000 => 0x4008000000000000 (Correct)
	# 0x00000000 0x40080000 => 0x4008000000000000 (Correct)
	# 0x00000000 0x40080000 => 0x4008000000000000 (Correct)
	
	.size	jacobi1d, .-jacobi1d
	.section	.note.GNU-stack, "", @progbits
