	.text
	.globl scal
	.type scal, @function

scal:
	# Arguments:
	#   %rdi = n
	#   %xmm0 = a
	#   %rsi = x (pointer to array)

	# Save the scalar 'a' in %xmm2 so we can use %ymm1 for the broadcast
	movsd %xmm0, %xmm2

	# Save n in %r9 so we can compute the tail later
	mov %rdi, %r9

	# Compute vector loop count: n / 4
	mov %rdi, %r8
	shrl $2, %r8

	# Compute remainder: n % 4
	mov %rdi, %r10
	andl $3, %r10

	# Broadcast 'a' from %xmm2 (which has 'a' in the low 64 bits) to %ymm1
	vbroadcastsd %xmm2, %ymm1

	# Main vector loop
.Lvec_loop:
	test %r8, %r8
	jle .Lvec_done
	vmovupd (%rsi), %ymm0
	vmulpd %ymm1, %ymm0, %ymm0
	vmovupd %ymm0, (%rsi)
	add $32, %rsi
	dec %r8
	jmp .Lvec_loop
.Lvec_done:

	# Tail loop
.Ltail_loop:
	test %r10, %r10
	jle .Ltail_done
	movsd (%rsi), %xmm0
	mulsd %xmm2, %xmm0
	movsd %xmm0, (%rsi)
	add $8, %rsi
	dec %r10
	jmp .Ltail_loop
.Ltail_done:

	ret
	.size scal, .-scal
