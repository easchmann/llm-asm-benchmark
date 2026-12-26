# popcount: void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64: rdi = n, rsi = a, rdx = counts
#
# AVX2 main loop (4 elements per iteration): per-nibble popcount LUT with
# vpshufb, per-byte sums with vpaddb, and per-qword horizontal sums with
# vpsadbw. Scalar SWAR tail for the remaining n % 4 elements (and n < 4).
# Leaf function: no calls, no stack frame, no callee-saved registers used.

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	xorl	%ecx, %ecx			# i = 0
	movq	%rdi, %r8
	andq	$-4, %r8			# n4 = n & ~3 (elements covered by vector loop)
	je	.Ltail_setup			# n < 4: skip the vector part entirely

	vmovdqa	.Llut(%rip), %ymm4		# popcount(nibble) table, duplicated per lane
	vmovdqa	.Lnib(%rip), %ymm5		# 0x0F in every byte
	vpxor	%ymm6, %ymm6, %ymm6		# all-zero (vpsadbw operand)

	.p2align	4
.Lvec_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm0		# a[i .. i+3]
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2		# per-byte high nibble (upper bits clean)
	vpand	%ymm5, %ymm0, %ymm1		# per-byte low nibble
	vpshufb	%ymm1, %ymm4, %ymm1		# popcounts of low nibbles
	vpshufb	%ymm2, %ymm4, %ymm2		# popcounts of high nibbles
	vpaddb	%ymm2, %ymm1, %ymm1		# per-byte popcounts (0..8, no wrap)
	vpsadbw	%ymm6, %ymm1, %ymm1		# sum each group of 8 bytes -> qword counts
	vmovdqu	%ymm1, (%rdx,%rcx,8)		# counts[i .. i+3]
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jl	.Lvec_loop				# while i < n4

.Ltail_setup:
	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0F0F0F0F0F0F0F0F, %r11

.Ltail_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone				# while i < n
	movq	(%rsi,%rcx,8), %rax		# v = a[i]
	movq	%rax, %r8
	shrq	$1, %r8
	andq	%r9, %r8
	subq	%r8, %rax			# v -= (v >> 1) & 0x5555...
	movq	%rax, %r8
	shrq	$2, %r8
	andq	%r10, %rax
	andq	%r10, %r8
	addq	%r8, %rax			# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	andq	%r11, %rax			# v = (v + (v >> 4)) & 0x0F0F...
	movq	%rax, %r8
	shrq	$8, %r8
	addq	%r8, %rax			# fold by 8
	movq	%rax, %r8
	shrq	$16, %r8
	addq	%r8, %rax			# fold by 16
	movq	%rax, %r8
	shrq	$32, %r8
	addq	%r8, %rax			# fold by 32
	andq	$0x7F, %rax			# count is 0..64
	movq	%rax, (%rdx,%rcx,8)		# counts[i]
	incq	%rcx
	jmp	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Llut:						# popcount of nibbles 0..15, in both lanes
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnib:						# 0x0F broadcast to all 32 bytes
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.section	.note.GNU-stack,"",@progbits
