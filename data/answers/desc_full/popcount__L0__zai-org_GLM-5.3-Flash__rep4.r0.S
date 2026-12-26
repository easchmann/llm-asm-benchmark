# popcount(long n, const unsigned long *a, long *counts)
#
# Computes the population count (number of set bits) of each element of a
# and stores the results in counts.  Uses an AVX2 vectorized SWAR bit
# counting kernel for groups of 4 elements and a scalar SWAR kernel for
# the 1..3 element tail.

	.section .rodata
	.align 32
.Lb55:
	.quad 0x5555555555555555, 0x5555555555555555
.Lb33:
	.quad 0x3333333333333333, 0x3333333333333333
.Lb0f:
	.quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts

	# Split n into full 4-element groups and a tail count
	mov   rcx, rdi                # rcx = n
	mov   r8,  rcx
	and   r8d, 3                  # r8 = tail element count (n & 3)
	shr   rcx, 2                  # rcx = number of full 4-element groups

	# Load scalar SWAR constants (used by the tail loop)
	movabs r9,  0x5555555555555555
	movabs r10, 0x3333333333333333
	movabs r11, 0x0f0f0f0f0f0f0f0f
	movabs r12, 0x0101010101010101

	# Load vector SWAR constants
	lea   rax, [rip + .Lb55]
	vmovdqa ymm4, [rax]           # 0x5555...
	lea   rax, [rip + .Lb33]
	vmovdqa ymm5, [rax]           # 0x3333...
	lea   rax, [rip + .Lb0f]
	vmovdqa ymm6, [rax]           # 0x0f0f...
	vpxor ymm2, ymm2, ymm2        # zero

	# ---- main loop: 4 elements per iteration ----
	test  rcx, rcx
	jz    .Ltail
.Lloop:
	vmovdqu ymm0, [rsi]
	# x = x - ((x >> 1) & 0x5555...)
	vpsrlq  ymm1, ymm0, 1
	vpand   ymm1, ymm1, ymm4
	vpsubq  ymm0, ymm0, ymm1
	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	vpand   ymm0, ymm0, ymm5
	vpsrlq  ymm1, ymm0, 2
	vpand   ymm1, ymm1, ymm5
	vpaddq  ymm0, ymm0, ymm1
	# x = (x + (x >> 4)) & 0x0f0f...
	vpsrlq  ymm1, ymm0, 4
	vpaddq  ymm0, ymm0, ymm1
	vpand   ymm0, ymm0, ymm6
	# each byte now holds the popcount of its byte; sum bytes per qword
	vpsadbw ymm0, ymm0, ymm2      # yields one qword popcount per element
	vmovdqu [rdx], ymm0
	add   rsi, 32
	add   rdx, 32
	dec   rcx
	jnz   .Lloop

	# ---- scalar tail: 0..3 elements ----
.Ltail:
	test  r8, r8
	jz    .Ldone
.Ltail_loop:
	mov   rax, [rsi]
	# x = x - ((x >> 1) & 0x5555...)
	mov   r13, rax
	shr   r13, 1
	and   r13, r9
	sub   rax, r13
	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	mov   r13, rax
	shr   r13, 2
	and   r13, r10
	and   rax, r10
	add   rax, r13
	# x = (x + (x >> 4)) & 0x0f0f...
	mov   r13, rax
	shr   r13, 4
	add   rax, r13
	and   rax, r11
	# sum bytes into the top byte
	imul  rax, r12
	shr   rax, 56
	mov   [rdx], rax
	add   rsi, 8
	add   rdx, 8
	dec   r8
	jnz   .Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size popcount, . - popcount

	.section .note.GNU-stack,"",@progbits
