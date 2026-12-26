	.file	"axpy.S"
	.globl	axpy
	.type	axpy, @function

axpy:
	# System V AMD64 ABI:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (const double*)
	# rdx = y (double*)

	# Check if n == 0 (though spec says n >= 1, be safe)
	movq	%rdi, %r8
	# r8 = n

	# We'll process 4 doubles at a time using YMM (256-bit, 4 doubles)
	# First, handle the unaligned/remainder tail so that we can do
	# aligned-ish processing, or just do a simple loop.
	# Actually, for simplicity and correctness, let's do a straightforward
	# loop with 4-wide unroll using YMM.

	# Load a into YMM0
	movsd	%xmm0, %xmm1
	movhpd	%xmm0, %xmm1    # This doesn't work as I want

	# Better approach: use broadcast
	# Let's save a in a register
	movapd	%xmm0, %xmm1
	# Broadcast to all 4 elements of a YMM register
	vbroadbcastsd	%xmm1, %ymm1

	# Set up pointers
	# rsi = x, rdx = y
	# We'll use rsi and rdx as pointers, and r8 as counter

	# We want to do 4-wide. Let's compute how many 4-wide chunks we can do.
	# n is in r8

	# Save rsi and rdx to registers for pointer arithmetic
	# Actually, let's just use rsi and rdx directly, incrementing by 32 bytes (4*8)

	# Number of 4-wide iterations = n / 4
	# Remainder = n % 4

	# Let's just do a simple loop that processes up to 4 at a time,
	# but first handle the main body in steps of 4.

	# To keep it simple and correct, let's do a single loop with 4-wide
	# processing when possible.

	# Move a to a YMM register using broadcast
	vbroadcastsd	%xmm1, %ymm1   # YMM1 = a in all 4 lanes

	# We need to be careful about alignment. Let's just use unaligned loads/stores
	# which is fine on modern CPUs.

	# Let's process in chunks of 4:
	movq	%r8, %rcx
	sarq	$2, %rcx    # rcx = n / 4 (number of 4-wide iterations)

	# Main loop: process 4 doubles per iteration
.Laxpy_loop:
	testq	%rcx, %rcx
	je	.Laxpy_loop_end

	# Load 4 doubles from x (at rsi)
	vmovupd	(%rsi), %ymm2
	# Load 4 doubles from y (at rdx)
	vmovupd	(%rdx), %ymm3
	# Compute y = a * x + y
	vmulpd	%ymm2, %ymm1, %ymm4   # YMM4 = a * x
	vaddpd	%ymm3, %ymm4, %ymm4   # YMM4 = a * x + y
	# Store back to y
	vmovupd	%ymm4, (%rdx)

	# Advance pointers by 32 bytes
	addq	$32, %rsi
	addq	$32, %rdx

	# Decrement counter
	decq	%rcx
	jmp	.Laxpy_loop

.Laxpy_loop_end:
	# Now handle the remainder: n % 4 elements
	movq	%r8, %rcx
	andq	$3, %rcx   # rcx = n % 4

.Laxpy_tail:
	testq	%rcx, %rcx
	je	.Laxpy_done

	# Process one double at a time
	# Load x[i]
	movsd	(%rsi), %xmm2
	# Load y[i]
	movsd	(%rdx), %xmm3
	# Compute a * x + y
	vmulpd	%xmm1, %xmm2, %xmm4   # XMM4 = a * x[i] (only low 64 bits matter, but we multiply whole)
	vaddpd	%xmm3, %xmm4, %xmm4   # XMM4 = a * x[i] + y[i]
	# Store y[i]
	movsd	%xmm4, (%rdx)

	# Advance pointers by 8 bytes
	addq	$8, %rsi
	addq	$8, %rdx

	# Decrement
	decq	%rcx
	jmp	.Laxpy_tail

.Laxpy_done:
	vzeroupper
	ret

	.size	axpy, .-axpy
