	.file	"axpy.s"
	.globl	axpy
	.type	axpy, @function

axpy:
	pushq	%rbp
	movq	%rsp, %rbp
	# Save callee-saved registers we might use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rax

	# Arguments:
	# %rdi = n
	# %rsi = a (as double, in xmm0 typically for System V)
	# Wait, in System V, double is passed in XMM0.
	# So the double 'a' is in %xmm0
	# %rdx = x
	# %rcx = y

	# Let's verify: System V AMD64 ABI:
	# int64_t (n) -> %rdi
	# double (a) -> %xmm0
	# pointer (x) -> %rdx
	# pointer (y) -> %rcx

	# We need to process n elements.
	# Each element is a double (8 bytes).
	# We can use AVX2 to process 4 doubles at a time (32 bytes).

	# Let's use AVX2:
	# Load a into a YMM register (broadcast)
	# Loop over 4 doubles at a time.

	# First, handle the case where n might not be a multiple of 4.
	# We'll process the main loop in chunks of 4, then handle the remainder.

	# But we need to be careful: we can only use AVX2 if we know the CPU supports it.
	# The problem says we may use AVX2, so let's assume it's available.
	# Actually, we should check for AVX2 support, but the problem says "You may use SSE2, AVX and AVX2 instructions."
	# So let's just use AVX2.

	# However, to be safe, let's use SSE2 for the main loop since it's more universally available?
	# No, the problem explicitly says we may use AVX2. Let's use AVX2 for efficiency.

	# But we need to handle the case where n < 4.

	# Let's store the double 'a' from %xmm0 to a YMM register.
	# First, we need to broadcast it to all 4 lanes.

	# Save a to stack or a register? We can keep it in a YMM register.
	# Let's use %ymm0 for 'a'.

	movapd	%xmm0, %xmm1	# Temp copy of a
	# Broadcast to YMM
	# We can use vmovddup or vbroadcastsd
	# Since a is a scalar double, we broadcast it.
	
	# Actually, let's just use vmovsd and then vbroadcastsd, or simpler:
	# Since we're in 128-bit mode initially, let's just work with 128-bit for simplicity?
	# No, let's use 256-bit.

	# Let me reconsider: use SSE2 (128-bit) to be safe, processing 2 doubles at a time.
	# Or use AVX2 (256-bit) processing 4 doubles at a time.

	# Let's use AVX2. We need to check if AVX2 is available? The problem says we may use it, so I'll assume the target supports it.
	
	# Actually, to be safe and portable within the "may use" constraint, let's use SSE2 (128-bit) which processes 2 doubles at a time.
	# This is simpler and doesn't require checking AVX2 support.

	# Let's use SSE2:
	# a is in %xmm0. We broadcast it to %xmm0 (it's already a scalar, so we can use it directly with mulpd? No, mulpd does element-wise multiply.
	# We need to broadcast a to both lanes.

	# %xmm0 contains [a, a] if we broadcast, but it only contains a in the low 64 bits.
	# We need to use unpack or shufpd to broadcast.

	# Let's use:
	#   movsd %xmm0, %xmm1   # %xmm1 = [a, 0] (or garbage in high)
	#   unpcklpd %xmm1, %xmm1  # %xmm1 = [a, a]
	# Actually: movsd moves scalar double, so %xmm1 = [a, 0] (high 64 bits are zero? No, movsd only writes the low 64 bits, high bits are undefined but typically zero if we zeroed it).
	# Better: use movapd after zeroing, or use shuffle.

	# Let's do:
	#   movapd %xmm0, %xmm1
	#   shufpd $0x1, %xmm1, %xmm1   # This shuffles: [a, a] if %xmm1 was [a, something]? 
	# Actually shufpd $0, src, dst: dst = [src[0], src[0], src[1], src[1]]
	# So if %xmm1 = [a, b], shufpd $0, %xmm1, %xmm1 gives [a, a, b, b]. Not quite.
	# We want [a, a].
	# shufpd $0x1, %xmm1, %xmm1: [src[1], src[0], src[1], src[0]] = [b, a, b, a]. Not quite.
	
	# Let's use unpcklpd:
	#   movsd %xmm0, %xmm1   # %xmm1 = [a, ???]
	#   unpcklpd %xmm1, %xmm1  # %xmm1 = [a, a] (unpcklpd interleaves low 64-bit lanes: [a, ???, a, ???] -> actually it takes the low 64-bit of src and dst and interleaves: dst[63:0]=src[63:0], dst[127:64]=src[63:0]? No.
	# unpcklpd: dst[63:0] = src[63:0], dst[127:64] = dst[63:0]? No.
	# unpcklpd src, dst: dst = [dst[63:0], src[63:0], dst[127:64], src[127:64]]? No.
	# unpcklpd: Interleaves low doublewords. dst[63:0] = dst[63:0], dst[127:64] = src[63:0].
	# So if dst = src = [a, b], then unpcklpd gives [a, a, b, b].
	# If we want [a, a], we can do:
	#   movsd %xmm0, %xmm1  # %xmm1 = [a, x] where x is garbage
	#   movapd %xmm1, %xmm2
	#   unpcklpd %xmm1, %xmm1  # %xmm1 = [a, a, x, x]
	# Then use the low 128 bits? No, we have 128 bits: [a, a, x, x]. We only care about the first two doubles? No, in SSE2 we process 2 doubles per 128-bit op.
	# So %xmm1 = [a, a] in the sense that the low 128 bits contain [a, a] if we ignore the high part? No, %xmm1 is 128 bits.
	# After unpcklpd %xmm1, %xmm1, %xmm1 = [a, a, x, x] where the 128 bits are [a, a, x, x] (4 x 32-bit, but we think of it as 2 x 64-bit doubles: [a, a]).
	# Yes! So %xmm1 now has [a, a] as two 64-bit doubles.

	# OK let me just do this cleanly:
	
	# Save a
	movsd	%xmm0, %xmm1
	# Broadcast a to both lanes of %xmm1
	# Use: shufpd with itself
	# Actually, the simplest: 
	#   movapd %xmm1, %xmm2
	#   unpcklpd %xmm1, %xmm2   # %xmm2 = [a, a, ???, ???] -> actually [a, a] in low 128 bits as two doubles
	# Hmm, unpcklpd %xmm1, %xmm2: %xmm2[63:0] = %xmm2[63:0] = a, %xmm2[127:64] = %xmm1[63:0] = a. So %xmm2 = [a, a]. 

	movapd	%xmm1, %xmm2
	unpcklpd	%xmm1, %xmm2   # %xmm2 = [a, a]

	# Now:
	# %rdi = n
	# %rdx = x
	# %rcx = y
	# %xmm2 = [a, a]

	# We'll process 2 doubles at a time.
	# Let n2 = n / 2, remainder r = n % 2.
	
	movq	%rdi, %r12   # n
	movq	%rdx, %r13   # x
	movq	%rcx, %r14   # y

	# Calculate n/2 and remainder
	shr	%r12, 1        # r12 = n/2
	and	%rdi, %rdi, 1   # rdi = n % 2 (remainder)
	# Wait, I overwrote rdi. Let me use a different reg.
	
	# Let me redo:
	# r12 = n
	# r13 = x
	# r14 = y
	# r15 = n/2
	# rdi = n%2 (we already have it in rdi from the and above, but I used rdi for n%2)
	
	# Actually, let me re-plan:
	# %rdi originally = n
	# Let me save n to %r12 first.
	
	# I already did: movq %rdi, %r12  # r12 = n
	# Then I did: shr %r12, 1   # r12 = n/2
	# Then: and %rdi, %rdi, 1  # rdi = n % 2
	# But I overwrote rdi. That's fine, I don't need original n anymore.
	
	# So:
	# %r12 = n/2
	# %rdi = n%2 (0 or 1)
	# %r13 = x
	# %r14 = y
	# %xmm2 = [a, a]

	# Main loop: process r12 pairs
	movq	%r12, %rax   # loop counter
	# We'll loop while rax > 0

.Lloop_sse:
	cmpq	$0, %rax
	je	.Lend_main

	# Load 2 doubles from x
	movapd	(%r13), %xmm0
	# Load 2 doubles from y
	movapd	(%r14), %xmm3
	# Multiply x by a
	mulpd	%xmm2, %xmm0
	# Add to y
	addpd	%xmm0, %xmm3
	# Store y
	movapd	%xmm3, (%r14)

	# Advance pointers
	leaq	16(%r13), %r13
	leaq	16(%r14), %r14
	decq	%rax
	jmp	.Lloop_sse

.Lend_main:
	# Handle remainder (0 or 1 element)
	testq	%rdi, %rdi
	jz	.Lcleanup

	# Process one more element
	movsd	(%r13), %xmm0
	movsd	(%r14), %xmm3
	mulsd	%xmm1, %xmm0    # %xmm1 has a (scalar)
	addsd	%xmm0, %xmm3
	movsd	%xmm3, (%r14)

.Lcleanup:
	# Restore registers and return
	popq	%rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
