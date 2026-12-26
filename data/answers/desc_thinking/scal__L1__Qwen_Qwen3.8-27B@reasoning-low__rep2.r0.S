	.globl scal
	.type scal, @function

scal:
	# rdi = n, xmm0 = a, rsi = x

	# Broadcast scalar double 'a' to all 4 lanes of a YMM register
	vmovapd    ymm1, xmm0
	vbroadcastsd ymm0, ymm1

	# r8 = pointer to one past the end of the array
	lea      r8, [rsi + rdi*8]

	# rdi = number of 32-byte (4-double) chunks
	shr      rdi, 2

	# Main loop: process 4 doubles at a time with AVX2
.Lloop:
	vmulpd   ymm2, ymm0, ymmword [rsi]
	vmovupd  ymmword [rsi], ymm2
	add      rsi, 32
	dec      rdi
	jnz      .Lloop

	# Remainder loop: handle 0–3 remaining doubles
.Lrem:
	cmp      rsi, r8
	je       .Ldone
	vmulsd   xmm1, xmm0, qword [rsi]
	vmovsd   qword [rsi], xmm1
	add      rsi, 8
	jmp      .Lrem

.Ldone:
	vzeroupper
	ret
