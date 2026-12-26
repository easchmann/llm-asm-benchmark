	.file	"scal.s"
	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	# Move n to r10, keep rsi as pointer
	mov		rdi, r10
	# Broadcast scalar a from xmm0 to ymm0
	vmovddup	ymm0, xmm0

	# Main loop: process 4 doubles at a time
.Lloop:
	cmp		r10, 4
	jl		.Lrem		# if n < 4, jump to remainder

	vmovupd	ymm1, (rsi)		# load 4 doubles
	vmulpd	ymm1, ymm0, ymm1	# multiply by a
	vmovupd	(rsi), ymm1		# store back
	add		rsi, 32		# advance pointer by 32 bytes
	sub		r10, 4		# decrease count
	cmp		r10, 4
	jge		.Lloop

	# Remainder handling: process 1-3 remaining elements
.Lrem:
	test	r10, r10
	jz		.Lend

.Lrem_loop:
	movsd	xmm1, (rsi)		# load 1 double
	mulsd	xmm1, xmm0		# multiply by a
	movsd	(rsi), xmm1		# store back
	add		rsi, 8		# advance pointer by 8 bytes
	dec		r10
	jnz		.Lrem_loop

.Lend:
	ret
	.size	scal, .-scal

	.ident	"GCC: (GNU) 12.0.0"
	.section	.note.GNU-stack,"",@progbits
