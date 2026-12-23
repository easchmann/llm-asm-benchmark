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
	vbroadcastsd %xmm0, %ymm1

	movq	%rdi, %rcx			# rcx = n (countdown)

	# Main loop: process 8 doubles per iteration
	cmpq	$8, %rcx
	jl	L_tail

L_loop:
	vmovapd	(%rsi), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovapd	%ymm2, (%rdx)
	vmovapd	32(%rsi), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm3
	vaddpd	32(%rdx), %ymm3, %ymm3
	vmovapd	%ymm3, 32(%rdx)
	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rcx
	cmpq	$8, %rcx
	jae	L_loop

L_tail:
	# rcx is now 0..7
	cmpq	$4, %rcx
	jb	L_scalar
	vmovapd	(%rsi), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovapd	%ymm2, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx

L_scalar:
	# rcx is now 0..3: handle remainder element-by-element
	cmpq	$0, %rcx
	je	L_done
L_rem_loop:
	vmulsd	(%rsi), %xmm1, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	L_rem_loop

L_done:
	ret
