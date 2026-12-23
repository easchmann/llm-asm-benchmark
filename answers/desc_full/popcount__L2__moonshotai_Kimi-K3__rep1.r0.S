	.text
	.globl	popcount
	.type	popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
	xorl	%eax, %eax		# i = 0
	movq	%rdi, %r10
	andq	$-4, %r10		# vector limit: n rounded down to multiple of 4

	vmovdqa	.Llut(%rip), %ymm5	# per-byte popcount LUT for nibbles (both lanes)
	vmovdqa	.Lmask(%rip), %ymm6	# 0x0f per byte
	vpxor	%ymm4, %ymm4, %ymm4	# zero

.Lvec:
	cmpq	%r10, %rax
	jae	.Ltail
	vmovdqu	(%rsi,%rax,8), %ymm0	# load a[i..i+3]
	vpsrlw	$4, %ymm0, %ymm1	# high nibbles (with junk) ...
	vpand	%ymm6, %ymm1, %ymm1	# ... cleaned to 0..15
	vpand	%ymm6, %ymm0, %ymm0	# low nibbles
	vpshufb	%ymm0, %ymm5, %ymm0	# popcount of low nibbles
	vpshufb	%ymm1, %ymm5, %ymm1	# popcount of high nibbles
	vpaddb	%ymm1, %ymm0, %ymm0	# per-byte popcounts (0..8)
	vpsadbw	%ymm4, %ymm0, %ymm0	# sum each group of 8 bytes -> per-qword popcounts
	vmovdqu	%ymm0, (%rdx,%rax,8)	# store counts[i..i+3]
	addq	$4, %rax
	jmp	.Lvec

.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone
	movq	(%rsi,%rax,8), %rcx
	movq	%rcx, %r8
	shrq	$1, %r8
	movabsq	$0x5555555555555555, %r9
	andq	%r9, %r8
	subq	%r8, %rcx		# x -= (x >> 1) & 0x5555...
	movq	%rcx, %r8
	movabsq	$0x3333333333333333, %r9
	andq	%r9, %rcx
	shrq	$2, %r8
	andq	%r9, %r8
	addq	%r8, %rcx		# 2-bit partial sums
	movq	%rcx, %r8
	shrq	$4, %r8
	addq	%r8, %rcx		# 4-bit partial sums (may spill)
	movabsq	$0x0f0f0f0f0f0f0f0f, %r9
	andq	%r9, %rcx		# per-nibble counts
	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %rcx		# sum all bytes into top byte
	shrq	$56, %rcx
	movq	%rcx, (%rdx,%rax,8)
	incq	%rax
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.align 32
.Llut:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
	.rept	32
	.byte	0x0f
	.endr

	.section	.note.GNU-stack,"",@progbits
