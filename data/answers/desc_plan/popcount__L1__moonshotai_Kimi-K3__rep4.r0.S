	.text
	.globl	popcount
	.type	popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   %rdi = n, %rsi = a, %rdx = counts
# AVX2 nibble-LUT implementation: no calls, no stack frame,
# only caller-saved registers are used.
popcount:
	movq	%rdi, %r8
	andq	$-4, %r8			# r8 = n rounded down to a multiple of 4
	xorl	%eax, %eax			# i = 0

	vmovdqa	.LCtable(%rip), %ymm6		# nibble popcount LUT (duplicated in both lanes)
	vmovdqa	.LCmask(%rip), %ymm7		# 0x0f in every byte
	vpxor	%ymm4, %ymm4, %ymm4		# zero vector for VPSADBW

	testq	%r8, %r8
	jz	.Ltailsetup

	.p2align 4
.Lloop4:					# four elements (32 bytes) per iteration
	vmovdqu	(%rsi,%rax,8), %ymm0		# ymm0 = a[i..i+3]
	vpand	%ymm7, %ymm0, %ymm1		# low nibbles of each byte
	vpshufb	%ymm1, %ymm6, %ymm2		# popcount(low nibble)
	vpsrlw	$4, %ymm0, %ymm1		# move high nibbles into position
	vpand	%ymm7, %ymm1, %ymm1		# high nibbles of each byte
	vpshufb	%ymm1, %ymm6, %ymm3		# popcount(high nibble)
	vpaddb	%ymm3, %ymm2, %ymm3		# per-byte popcounts (0..8)
	vpsadbw	%ymm4, %ymm3, %ymm5		# sum each group of 8 bytes -> 4 qwords
	vmovdqu	%ymm5, (%rdx,%rax,8)		# counts[i..i+3]
	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lloop4

.Ltailsetup:
	movq	%rdi, %r9
	subq	%rax, %r9			# remaining elements: 0, 1, 2 or 3
	cmpq	$2, %r9
	jl	.Ltail1

	# ---- two-element tail (VEX 128-bit) ----
	vmovdqu	(%rsi,%rax,8), %xmm0		# exactly two qwords
	vpand	%xmm7, %xmm0, %xmm1
	vpshufb	%xmm1, %xmm6, %xmm2
	vpsrlw	$4, %xmm0, %xmm1
	vpand	%xmm7, %xmm1, %xmm1
	vpshufb	%xmm1, %xmm6, %xmm3
	vpaddb	%xmm3, %xmm2, %xmm3
	vpsadbw	%xmm4, %xmm3, %xmm5		# two qword popcounts
	vmovdqu	%xmm5, (%rdx,%rax,8)
	addq	$2, %rax
	subq	$2, %r9

.Ltail1:
	testq	%r9, %r9
	jz	.Ldone

	# ---- one-element tail (64-bit load/store, no overread) ----
	vmovq	(%rsi,%rax,8), %xmm0
	vpand	%xmm7, %xmm0, %xmm1
	vpshufb	%xmm1, %xmm6, %xmm2
	vpsrlw	$4, %xmm0, %xmm1
	vpand	%xmm7, %xmm1, %xmm1
	vpshufb	%xmm1, %xmm6, %xmm3
	vpaddb	%xmm3, %xmm2, %xmm3
	vpsadbw	%xmm4, %xmm3, %xmm5		# low qword = popcount
	vmovq	%xmm5, (%rdx,%rax,8)

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align 5
.LCtable:					# popcount(n) for n = 0..15, duplicated per 128-bit lane
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.LCmask:					# low-nibble mask in all 32 bytes
	.fill	32, 1, 0x0f

	.section	.note.GNU-stack,"",@progbits
