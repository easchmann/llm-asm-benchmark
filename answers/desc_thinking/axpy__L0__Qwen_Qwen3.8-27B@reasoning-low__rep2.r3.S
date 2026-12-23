	.text
	.globl axpy
	.type  axpy, @function

axpy:
	# Arguments (System V AMD64 ABI):
	#   rdi  = n
	#   xmm0 = a
	#   rsi  = x
	#   rdx  = y

	movq    %rdi, %r8            # r8 = n
	testq   %r8, %r8
	jle     .Ldone

	# Pointers
	movq    %rsi, %r10           # r10 = x
	movq    %rdx, %r11           # r11 = y

	# Broadcast a into all 4 lanes of ymm0
	vbroadcastsd %xmm0, %ymm0

	# Main loop: process 8 doubles per iteration (2 x YMM)
	movq    %r8, %rcx
	andq    $-8, %rcx            # number of elements in groups of 8

.Lmain:
	vmovupd  (%r10), %ymm1
	vmulpd   %ymm0, %ymm1, %ymm1
	vaddpd   (%r11), %ymm1, %ymm1
	vmovupd  %ymm1, (%r11)

	vmovupd  32(%r10), %ymm2
	vmulpd   %ymm0, %ymm2, %ymm2
	vaddpd   32(%r11), %ymm2, %ymm2
	vmovupd  %ymm2, 32(%r11)

	addq     $64, %r10
	addq     $64, %r11
	subq     $8, %rcx
	jne      .Lmain

	# Remainder: up to 7 scalar doubles
	movq     %r8, %r9
	andq     $7, %r9
	testq    %r9, %r9
	jz       .Ldone

.Lremainder:
	vmulsd   (%r10), %xmm0, %xmm1
	vaddsd   (%r11), %xmm1, %xmm1
	vmovsd   %xmm1, (%r11)
	addq     $8, %r10
	addq     $8, %r11
	decq     %r9
	jnz      .Lremainder

.Ldone:
	ret

	.size axpy, .-axpy
