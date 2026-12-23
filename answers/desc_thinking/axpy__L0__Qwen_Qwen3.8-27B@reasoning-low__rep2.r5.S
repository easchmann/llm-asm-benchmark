	.text
	.globl axpy
	.type  axpy, @function

axpy:
	# System V AMD64 ABI:
	#   rdi  = n
	#   xmm0 = a
	#   rsi  = x
	#   rdx  = y

	movq    %rdi, %rcx           # rcx = n
	testq   %rcx, %rcx
	jle     .Ldone

	movq    %rsi, %r8            # r8 = x
	movq    %rdx, %r9            # r9 = y

	# Broadcast a to both elements of xmm1
	movddup %xmm0, %xmm1        # xmm1 = [a, a]

	# Main loop: 2 doubles per iteration
	movq    %rcx, %r10
	shrq    $1, %r10             # r10 = n / 2 (number of iterations)

.Lmain:
	movupd  (%r8), %xmm2
	mulpd   %xmm1, %xmm2
	addpd   (%r9), %xmm2
	movupd  %xmm2, (%r9)
	addq    $16, %r8
	addq    $16, %r9
	decq    %r10
	jnz     .Lmain

	# Handle odd remainder (1 element)
	testq   $1, %rcx
	jz      .Ldone

	movsd   (%r8), %xmm2
	mulsd   %xmm0, %xmm2
	addsd   (%r9), %xmm2
	movsd   %xmm2, (%r9)

.Ldone:
	ret

	.size axpy, .-axpy
