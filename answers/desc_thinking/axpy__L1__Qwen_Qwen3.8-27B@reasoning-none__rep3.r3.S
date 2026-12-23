	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V x86-64 calling convention:
	#   rdi = n (long)
	#   xmm0 = a (double)
	#   rsi = x (const double*)
	#   rdx = y (double*)

	movq	%rdi, %r8          # save n in r8
	vmovsd	%xmm0, %xmm5     # save a in xmm5 (xmm5 = a)

	movq	%rsi, %r9          # r9 = pointer to x
	movq	%rdx, %r10         # r10 = pointer to y

	# Broadcast a to a YMM register for use in vector operations
	vbroadcastsd	%xmm5, %ymm4   # ymm4 = [a, a, a, a, a, a, a, a]

	movq	%r8, %rax          # rax = n for loop comparison
	shrq	$3, %rax           # rax = n / 8 (number of 8-element blocks)

	# Process 8 doubles at a time using YMM registers (256-bit)
	cmpl	$0, %eax
	jle	.Lskip_main_loop

.Lmain_loop:
	# Load 8 doubles from x
	vmovupd	0(%r9),   %ymm0
	vmovupd	16(%r9),  %ymm1
	vmovupd	32(%r9),  %ymm2
	vmovupd	48(%r9),  %ymm3
	vmovupd	64(%r9),  %ymm6
	vmovupd	80(%r9),  %ymm7
	vmovupd	96(%r9),  %ymm8
	vmovupd	112(%r9), %ymm9

	# Multiply each by a (broadcast a to ymm registers)
	vmulpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm4, %ymm9, %ymm9

	# Add corresponding y values
	vaddpd	0(%r10),   %ymm0, %ymm0
	vaddpd	16(%r10),  %ymm1, %ymm1
	vaddpd	32(%r10),  %ymm2, %ymm2
	vaddpd	48(%r10),  %ymm3, %ymm3
	vaddpd	64(%r10),  %ymm6, %ymm6
	vaddpd	80(%r10),  %ymm7, %ymm7
	vaddpd	96(%r10),  %ymm8, %ymm8
	vaddpd	112(%r10), %ymm9, %ymm9

	# Store results back to y
	vmovupd	%ymm0, 0(%r10)
	vmovupd	%ymm1, 16(%r10)
	vmovupd	%ymm2, 32(%r10)
	vmovupd	%ymm3, 48(%r10)
	vmovupd	%ymm6, 64(%r10)
	vmovupd	%ymm7, 80(%r10)
	vmovupd	%ymm8, 96(%r10)
	vmovupd	%ymm9, 112(%r10)

	# Advance pointers by 64 bytes (8 doubles * 8 bytes)
	addq	$64, %r9
	addq	$64, %r10

	# Decrement loop counter
	decq	%rax
	jne	.Lmain_loop

.Lskip_main_loop:
	# Handle remaining elements (n % 8)
	movq	%r8, %rax
	andq	$7, %rax           # rax = n % 8 (number of remaining elements)

	cmpq	$0, %rax
	jle	.Ldone

.Lscalar_loop:
	# Process one double at a time
	vmovsd	0(%r9), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vaddsd	0(%r10), %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r10)

	addq	$8, %r9
	addq	$8, %r10

	decq	%rax
	jne	.Lscalar_loop

.Ldone:
	ret

	.size axpy, .-axpy
