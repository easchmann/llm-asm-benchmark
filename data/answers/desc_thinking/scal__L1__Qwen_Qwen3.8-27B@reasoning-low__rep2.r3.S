	.globl scal
	.type scal, @function

scal:
	# rdi = n, xmm0 = a, rsi = x

	# Broadcast scalar double 'a' to all 4 lanes of ymm1
	vbroadcastsd %xmm0, %ymm1

	# r8 = pointer to one past the end of the array
	lea (%rsi, %rdi, 8), %r8

	# rdi = number of 4-double (32-byte) chunks
	shr $2, %rdi

	# Main loop: process 4 doubles at a time
.Lloop:
	vmovupd (%rsi), %ymm2
	vmulpd %ymm1, %ymm2, %ymm0
	vmovupd %ymm0, (%rsi)
	add $32, %rsi
	dec %rdi
	jnz .Lloop

	# Remainder loop: handle 0-3 remaining doubles
.Lrem:
	cmp %rsi, %r8
	je .Ldone
	vmovsd (%rsi), %xmm2
	vmulsd %xmm1, %xmm2, %xmm0
	vmovsd %xmm0, (%rsi)
	add $8, %rsi
	jmp .Lrem

.Ldone:
	vzeroupper
	ret
