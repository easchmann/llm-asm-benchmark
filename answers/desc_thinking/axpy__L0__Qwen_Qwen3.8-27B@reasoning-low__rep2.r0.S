	.text
	.globl axpy
	.type  axpy, @function

axpy:
	# Arguments (System V AMD64 ABI):
	#   rdi  = n
	#   xmm0 = a
	#   rsi  = x
	#   rdx  = y

	mov     r8, rdi            # r8 = n
	test    r8, r8
	jle     .Ldone

	# Pointers
	mov     r10, rsi           # r10 = x
	mov     r11, rdx           # r11 = y

	# Broadcast a into all 4 lanes of ymm0
	vmovddup ymm0, xmm0

	# Main loop: process 8 doubles per iteration (2 × YMM)
	mov     rcx, r8
	and     rcx, ~7            # number of elements in groups of 8

.Lmain:
	vmovupd  ymm1, [r10]
	vmulpd   ymm1, ymm0
	vaddpd   ymm1, [r11], ymm1
	vmovupd  [r11], ymm1

	vmovupd  ymm2, [r10+32]
	vmulpd   ymm2, ymm0
	vaddpd   ymm2, [r11+32], ymm2
	vmovupd  [r11+32], ymm2

	add      r10, 64
	add      r11, 64
	sub      rcx, 8
	jne      .Lmain

	# Remainder: up to 7 scalar doubles
	mov     r9, r8
	and     r9, 7
	test    r9, r9
	jz      .Ldone

.Lremainder:
	vmulsd   xmm1, [r10], xmm0
	vaddsd   xmm1, [r11], xmm1
	vmovsd   [r11], xmm1
	add      r10, 8
	add      r11, 8
	dec      r9
	jnz      .Lremainder

.Ldone:
	ret

	.size axpy, .-axpy
