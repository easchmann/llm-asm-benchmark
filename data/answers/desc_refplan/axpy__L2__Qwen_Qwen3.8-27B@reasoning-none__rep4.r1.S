	.text
	.globl axpy
	.type axpy, @function
axpy:
	# n in rdi, x in rsi, y in rdx, a in xmm0
	# Compute rax = n & -4 (multiple of 4, <= n)
	movq	%rdi, %rax
	andq	$-4, %rax

	# Broadcast a into ymm0 (4 doubles)
	vbroadcastsd	%xmm0, %ymm0

	# Vector loop: process 4 doubles at a time, i from 0 to rax step 4
	movq	$0, %rcx
	.align 4
.Lvector_loop:
	cmpq	%rcx, %rax
	jge	.Lvector_done

	# Load x[i..i+3] from x + 8*i
	vmovupd	(%rsi, %rcx, 8), %ymm1

	# Multiply by a
	vmulpd	%ymm0, %ymm1, %ymm1

	# Load y[i..i+3] from y + 8*i
	vmovupd	(%rdx, %rcx, 8), %ymm2

	# Add: y[i..i+3] = a*x[i..i+3] + y[i..i+3]
	vaddpd	%ymm1, %ymm2, %ymm2

	# Store back to y[i..i+3]
	vmovupd	%ymm2, (%rdx, %rcx, 8)

	# Advance by 4 elements
	addq	$4, %rcx
	jmp	.Lvector_loop

.Lvector_done:
	# Scalar loop: process remaining elements from rcx to n-1
	cmpq	%rcx, %rdi
	jge	.Lscalar_done

.Lscalar_loop:
	# y[i] = a * x[i] + y[i]
	movsd	(%rsi, %rcx, 8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdx, %rcx, 8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx, %rcx, 8)

	addq	$1, %rcx
	cmpq	%rcx, %rdi
	jl	.Lscalar_loop

.Lscalar_done:
	vzeroupper
	ret

	.size axpy, .-axpy
