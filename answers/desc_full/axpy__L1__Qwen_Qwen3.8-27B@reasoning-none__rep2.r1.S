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
	cmpq	$0, %rdi
	jle	.Laxpy_done

	# r8 = n
	movq	%rdi, %r8

	# Broadcast 'a' from xmm0 to ymm1 (4 copies of the double)
	vbroadcastsd	%xmm0, %ymm1

	# Set up pointers
	# rsi = x, rdx = y
	# We'll use rsi and rdx as pointers

	# Number of 4-wide iterations = n / 4
	movq	%r8, %rcx
	shr	$2, %rcx    # rcx = n / 4 (number of 4-wide iterations)

	# Main loop: process 4 doubles per iteration
.Laxpy_loop:
	testq	%rcx, %rcx
	je	.Laxpy_loop_end

	# Load 4 doubles from x (at rsi)
	vmovupd	(%rsi), %ymm2
	# Load 4 doubles from y (at rdx)
	vmovupd	(%rdx), %ymm3
	# Compute y = a * x + y
	vmulpd	%ymm1, %ymm2, %ymm4   # YMM4 = a * x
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
	vmovsd	(%rsi), %xmm2
	# Load y[i]
	vmovsd	(%rdx), %xmm3
	# Compute a * x + y
	vmulpd	%xmm0, %xmm2, %xmm4   # XMM4 = a * x[i]
	vaddpd	%xmm3, %xmm4, %xmm4   # XMM4 = a * x[i] + y[i]
	# Store y[i]
	vmovsd	%xmm4, (%rdx)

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
