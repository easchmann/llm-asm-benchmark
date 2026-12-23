	.file	"popcount.S"

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	# System V AMD64: rdi = n, rsi = a, rdx = counts
	test	%rdi, %rdi
	jle	.Ldone			# n >= 1 is guaranteed; keep it harmless anyway

	cmp	$4, %rdi
	jb	.Lscalar_setup		# 1..3 elements: go straight to the scalar loop

	# ---------------- AVX2 path: 4 elements (32 bytes) per iteration ----------------
	vpxor	%ymm2, %ymm2, %ymm2		# zero, used by vpsadbw
	vmovdqu	.Lm55(%rip), %ymm3
	vmovdqu	.Lm33(%rip), %ymm4
	vmovdqu	.Lm0f(%rip), %ymm5

	.p2align	4
.Lvec_loop:
	vmovdqu	(%rsi), %ymm0			# 4 x unsigned long
	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm3, %ymm1, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm0		# v = v - ((v >> 1) & 0x5555...)   2-bit counts

	vpsrlq	$2, %ymm0, %ymm1
	vpand	%ymm4, %ymm1, %ymm1
	vpand	%ymm4, %ymm0, %ymm0
	vpaddq	%ymm1, %ymm0, %ymm0		# v = (v & 3333) + ((v >> 2) & 3333)  4-bit counts

	vpsrlq	$4, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpand	%ymm5, %ymm0, %ymm0		# v = (v + (v >> 4)) & 0x0F0F...   8-bit counts

	vpsadbw	%ymm2, %ymm0, %ymm0		# sum the 8 bytes of each 64-bit lane
	vmovdqu	%ymm0, (%rdx)			# each lane already holds 0..64 as a full qword

	lea	32(%rsi), %rsi
	lea	32(%rdx), %rdx
	sub	$4, %rdi
	cmp	$4, %rdi
	jae	.Lvec_loop

	test	%rdi, %rdi
	jz	.Ldone

	# -------- scalar path: leftover 1..3 elements (and the whole thing if n < 4) --------
	# Same popcount algorithm as the vector body, done with the 64-bit multiply step.
.Lscalar_setup:
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0F0F0F0F0F0F0F0F, %r10
	movabs	$0x0101010101010101, %r11

	.p2align	4
.Lscalar_loop:
	mov	(%rsi), %rax
	mov	%rax, %rcx
	shr	$1, %rcx
	and	%r8, %rcx
	sub	%rcx, %rax			# v = v - ((v >> 1) & 0x5555...)

	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rcx
	and	%r9, %rax
	add	%rcx, %rax			# v = (v & 3333) + ((v >> 2) & 3333)

	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax			# v = (v + (v >> 4)) & 0x0F0F...

	imul	%r11, %rax			# keep the low 64 bits of the product
	shr	$56, %rax			# top byte = sum of the 8 byte counts

	mov	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lm55:	.quad	0x5555555555555555, 0x5555555555555555
	.quad	0x5555555555555555, 0x5555555555555555
.Lm33:	.quad	0x3333333333333333, 0x3333333333333333
	.quad	0x3333333333333333, 0x3333333333333333
.Lm0f:	.quad	0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

	.section	.note.GNU-stack,"",@progbits
