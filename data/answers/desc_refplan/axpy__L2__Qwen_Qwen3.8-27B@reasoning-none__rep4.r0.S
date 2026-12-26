	.text
	.globl axpy
	.type axpy, @function
axpy:
	# n in rdi, x in rsi, y in rdx, a in xmm0
	# Save nothing (all caller-saved), no stack needed.

	# Compute rax = n & -4 (multiple of 4, <= n)
	movq	%rdi, %rax
	andq	$-4, %rax

	# Broadcast a into ymm0 (4 doubles)
	vbroadcastsd	%xmm0, %ymm0

	# Pointer setup
	# Use rsi = x, rdx = y, and a loop counter in rcx (index i)
	# We'll iterate i from 0 to rax-1 in steps of 4.
	# Address: x + 8*i, y + 8*i

	# Vector loop: process 4 doubles at a time
	movq	$0, %rcx
	.align 4
.Lvector_loop:
	cmpq	%rcx, %rax
	jge	.Lvector_done

	# Load x[i..i+3]
	# Address: rsi + 8*rcx
	# Compute address: 8*rcx is in (8*rcx). We can use scale.
	# But rcx is index; we need byte offset. Let's use a base + scale approach.
	# Actually, we can use: [rsi + rcx*8]
	vmovupd	16*0(%rsi, %rcx, 8), %ymm1   # Wait, ymm1 is 32 bytes. We need 4 doubles = 32 bytes.
	# Actually: 4 doubles = 32 bytes. The offset is 8*i for the start.
	# But the immediate for scale must be 1,2,4,8. 8*rcx gives byte offset.
	# Let me fix: the displacement is 0, scale is 8, index is rcx.
	# vpmovupd %ymm1, (%rsi, %rcx, 8) -- this loads 32 bytes from rsi + rcx*8.

	# Correct approach:
	# Base: rsi, Index: rcx, Scale: 8, Displacement: 0
	# This gives address rsi + rcx*8, which is &x[i].
	# We load 32 bytes (4 doubles) from there.

	# Let me redo properly:
	# We need to load 4 consecutive doubles starting at x + i.
	# Address = rsi + 8*rcx
	# Use: vinsertf128 or just vmovupd with appropriate addressing.

	# Let me use a cleaner approach with explicit address calculation or use the addressing mode.

	# I'll use:
	#   lea 8*? -- no, let's just use the scaled index.
	
	# Reload properly:
	# ymm1 = x[i..i+3] = [rsi + rcx*8], 32 bytes
	vmovupd	(%rsi, %rcx, 8), %ymm1   # This loads 32 bytes? No!
	# vmovupd with ymm dest loads 32 bytes. The addressing mode (%rsi, %rcx, 8) gives a single address.
	# Yes, it loads 32 bytes from that address. That's correct for 4 doubles.

	# Multiply ymm1 by ymm0 (a broadcast)
	vmulpd	%ymm0, %ymm1, %ymm1

	# Load y[i..i+3]
	vmovupd	(%rdx, %rcx, 8), %ymm2

	# Add: ymm2 += ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# Store back to y[i..i+3]
	vmovupd	%ymm2, (%rdx, %rcx, 8)

	# Advance by 4
	addq	$4, %rcx
	jmp	.Lvector_loop

.Lvector_done:
	# Scalar loop: process remaining elements from rcx to n-1
	cmpq	%rcx, %rdi
	jge	.Lscalar_done

.Lscalar_loop:
	# i = rcx
	# y[i] = a * x[i] + y[i]
	# Use scalar double precision.

	# Load x[i]
	movsd	(%rsi, %rcx, 8), %xmm1

	# Multiply by a (xmm0 still holds a)
	mulsd	%xmm0, %xmm1

	# Load y[i]
	movsd	(%rdx, %rcx, 8), %xmm2

	# Add
	addsd	%xmm1, %xmm2

	# Store
	movsd	%xmm2, (%rdx, %rcx, 8)

	addq	$1, %rcx
	cmpq	%rcx, %rdi
	jl	.Lscalar_loop

.Lscalar_done:
	vzeroupper
	ret

	.size axpy, .-axpy
