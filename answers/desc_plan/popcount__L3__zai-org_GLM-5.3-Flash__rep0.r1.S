# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# rdi = n, rsi = a, rdx = counts
# Uses AVX2 for the main loop (4 qwords per iteration), scalar SWAR tail.

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# r8 = n & 3  (tail element count)
	movq	%rdi, %r8
	andq	$3, %r8
	# rcx = number of complete 4-element groups = n >> 2
	movq	%rdi, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jz	.Ltail

	vmovdqa	.Llut(%rip), %ymm2	# popcount LUT in both 128-bit lanes
	vmovdqa	.Lnib(%rip), %ymm3	# byte mask 0x0F
	vpxor	%ymm4, %ymm4, %ymm4	# zero vector for vpsadbw

	# ---- main vector loop: 4 qwords (32 bytes) per iteration ----
.Lloop:
	vmovdqu	(%rsi), %ymm0		# raw block, unaligned by design
	vpand	%ymm3, %ymm0, %ymm1	# low nibbles
	vpshufb	%ymm1, %ymm2, %ymm1	# per-byte low-nibble counts
	vpsrlw	$4, %ymm0, %ymm0	# shift nibbles down by 4
	vpand	%ymm3, %ymm0, %ymm0	# high nibbles
	vpshufb	%ymm0, %ymm2, %ymm0	# per-byte high-nibble counts
	vpaddb	%ymm0, %ymm1, %ymm1	# per-byte popcounts, 0..8
	vpsadbw	%ymm1, %ymm4, %ymm1	# per-qword byte sums -> counts 0..64
	vmovdqu	%ymm1, (%rdx)		# store 4 result longs
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lloop

	# ---- scalar SWAR tail: n & 3 elements ----
.Ltail:
	movabs	$0x5555555555555555, %r9
	movabs	$0x3333333333333333, %r10
	movabs	$0x0F0F0F0F0F0F0F0F, %r11
	movabs	$0x0101010101010101, %rdi	# rdi is scratch now; byte-sum multiplier
	testq	%r8, %r8
	jz	.Ldone

.Ltail_loop:
	movq	(%rsi), %rax		# load qword, zero-extended
	# x = x - ((x >> 1) & 0x5555...)
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r9, %rcx
	subq	%rcx, %rax
	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r10, %rcx		# (x >> 2) & 0x3333...
	movq	%rax, %r9		# r9 (0x5555) is dead now; reuse as scratch
	andq	%r10, %r9		# x & 0x3333...
	addq	%r9, %rax
	addq	%rcx, %rax
	# x = (x + (x >> 4)) & 0x0F0F...  : one byte per source byte, 0..8
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r11, %rax
	# sum all bytes into the top byte: (x * 0x0101...) >> 56
	imulq	%rdi, %rax
	shrq	$56, %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.balign 32
.Llut:
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.balign 32
.Lnib:
	.byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
	.byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
	.byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
	.byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
