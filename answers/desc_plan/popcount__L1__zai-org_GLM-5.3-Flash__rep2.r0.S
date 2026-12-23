# popcount(long n, const unsigned long *a, long *counts)
# GNU as, AT&T syntax, x86-64 Linux, System V AMD64 ABI
# AVX2 implementation; no POPCNT instruction, no function calls.

	.text
	.globl popcount
	.type  popcount, @function
	.align 16
popcount:
	# rdi = n, rsi = a, rdx = counts  (all call-clobbered; no saves needed)

	# rcx = number of full 4-element (32-byte) vector groups = n >> 2
	movq	%rdi, %rcx
	shrq	$2, %rcx

	# r8 = tail count = n & 3
	movq	%rdi, %r8
	andq	$3, %r8

	# Load constants once:
	# ymm8 = nibble popcount lookup table (both lanes identical)
	# ymm9 = 0x0f in every byte
	# ymm10 = zero
	leaq	LUT(%rip), %r11
	vmovdqa	(%r11), %ymm8
	leaq	MASK0F(%rip), %r11
	vmovdqa	(%r11), %ymm9
	vpxor	%ymm10, %ymm10, %ymm10

	# ---- main vector loop: 4 elements (32 bytes) per iteration ----
	testq	%rcx, %rcx
	je	L_tail

L_vec_loop:
	vmovdqu	(%rsi), %ymm1
	vmovdqa	%ymm1, %ymm2
	vpsrlw	$4, %ymm2, %ymm2	# bytes shifted right by 4 (junk cleaned by mask)
	vpand	%ymm9, %ymm1, %ymm1	# low nibbles
	vpand	%ymm9, %ymm2, %ymm2	# high nibbles
	vpshufb	%ymm8, %ymm1, %ymm1	# popcount of low nibbles
	vpshufb	%ymm8, %ymm2, %ymm2	# popcount of high nibbles
	vpaddb	%ymm2, %ymm1, %ymm1	# popcount of each byte (0..8)
	vpsadbw	%ymm10, %ymm1, %ymm1	# widen: per-64-bit-word byte sum = popcount
	vmovdqu	%ymm1, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	L_vec_loop

	# ---- tail: 1..3 elements, one 64-bit element per iteration ----
L_tail:
	testq	%r8, %r8
	je	L_done

L_tail_loop:
	movq	(%rsi), %xmm1		# load 8 bytes (zero-extends upper lanes)
	vmovdqa	%xmm1, %xmm2
	vpsrlw	$4, %xmm2, %xmm2
	vpand	%xmm9, %xmm1, %xmm1
	vpand	%xmm9, %xmm2, %xmm2
	vpshufb	%xmm8, %xmm1, %xmm1
	vpshufb	%xmm8, %xmm2, %xmm2
	vpaddb	%xmm2, %xmm1, %xmm1
	vpsadbw	%xmm10, %xmm1, %xmm1
	movq	%xmm1, %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	L_tail_loop

L_done:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.align 32
LUT:
	# popcount of each nibble 0..15, duplicated in both 128-bit lanes
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
MASK0F:
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
