	.text
	.globl popcount
	.type popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * Vectorized popcount using AVX2 SWAR (SIMD within a register) and
 * vpsadbw for byte-summing, plus a scalar SWAR tail.
 */
popcount:
	# %rdi = n, %rsi = a, %rdx = counts
	cmpq	$8, %rdi
	jl	.Ltail

	vpbroadcastq	.LC0(%rip), %ymm8
	vpbroadcastq	.LC1(%rip), %ymm9
	vpbroadcastq	.LC2(%rip), %ymm10

.Lloop_avx2:
	vmovdqu	(%rsi), %ymm0
	vmovdqu	32(%rsi), %ymm1

	# Step 1: (x & 0x55..) + ((x>>1) & 0x55..)
	vpsrlq	$1, %ymm0, %ymm2
	vpand	%ymm8, %ymm0, %ymm3
	vpand	%ymm8, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm0

	vpsrlq	$1, %ymm1, %ymm2
	vpand	%ymm8, %ymm1, %ymm3
	vpand	%ymm8, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm1

	# Step 2: (x & 0x33..) + ((x>>2) & 0x33..)
	vpsrlq	$2, %ymm0, %ymm2
	vpand	%ymm9, %ymm0, %ymm3
	vpand	%ymm9, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm0

	vpsrlq	$2, %ymm1, %ymm2
	vpand	%ymm9, %ymm1, %ymm3
	vpand	%ymm9, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm1

	# Step 3: x = (x + (x>>4)) & 0x0f..
	vpsrlq	$4, %ymm0, %ymm2
	vpaddq	%ymm0, %ymm2, %ymm0
	vpand	%ymm10, %ymm0, %ymm0

	vpsrlq	$4, %ymm1, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm1
	vpand	%ymm10, %ymm1, %ymm1

	# Sum bytes in each 8-byte group (absolute diff with 0)
	vpxor	%ymm2, %ymm2, %ymm2
	vpsadbw	%ymm2, %ymm0, %ymm0
	vpsadbw	%ymm2, %ymm1, %ymm1

	vmovdqu	%ymm0, (%rdx)
	vmovdqu	%ymm1, 32(%rdx)

	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rdi
	cmpq	$8, %rdi
	jge	.Lloop_avx2

.Ltail:
	cmpq	$0, %rdi
	je	.Ldone

	movq	$0x5555555555555555, %r8
	movq	$0x3333333333333333, %r9
	movq	$0x0f0f0f0f0f0f0f0f, %r10
	movq	$0x0101010101010101, %r11

.Lloop_tail:
	movq	(%rsi), %rax

	movq	%rax, %rcx
	andq	%r8, %rcx
	shrq	$1, %rax
	andq	%r8, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	andq	%r9, %rcx
	shrq	$2, %rax
	andq	%r9, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop_tail

.Ldone:
	vzeroupper
	ret

	.section .rodata
	.align 32
.LC0:
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
.LC1:
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
.LC2:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f

	.section .note.GNU-stack,"",@progbits
