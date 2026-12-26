	.text
	.globl axpy
	.type axpy, @function
	.size axpy, .-axpy

axpy:
	# Arguments (System V AMD64 ABI):
	#   %rdi  = n
	#   %xmm0 = a
	#   %rsi  = x
	#   %rdx  = y

	# Broadcast scalar 'a' into a 256-bit register
	vshufps	$1, %xmm0, %xmm0, %xmm1
	vinsertf128 $1, %xmm1, %xmm1, %ymm1

	movq	%rdi, %rcx			# rcx = n (countdown)

	# Main loop: process 8 doubles per iteration
	cmpq	$8, %rcx
	jl	L_tail

L_loop:
	vmulpd	%ymm1, (%rsi), %ymm2
	vaddpd	%ymm2, (%rdx), %ymm2
	vmovapd	%ymm2, (%rdx)
	vmulpd	%ymm1, 32(%rsi), %ymm3
	vaddpd	%ymm3, 32(%rdx), %ymm3
	vmovapd	%ymm3, 32(%rdx)
	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rcx
	cmpq	$8, %rcx
	jae	L_loop

L_tail:
	# rcx is now 0..7
	# Process up to 4 more with a single 256-bit operation
	cmpq	$4, %rcx
	jb	L_scalar
	vmulpd	%ymm1, (%rsi), %ymm2
	vaddpd	%ymm2, (%rdx), %ymm2
	vmovapd	%ymm2, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx

L_scalar:
	# rcx is now 0..3: handle remainder element-by-element
	cmpq	$0, %rcx
	je	L_done
L_rem_loop:
	vmulsd	(%rsi), %xmm0, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	L_rem_loop

L_done:
	ret
