	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	cmpq	$4, %rdi
	jl	.Ltail

	vpxor	%ymm0, %ymm0, %ymm0
	vmovdqu	.Lpopcount_nibble_lut(%rip), %ymm14
	vmovdqu	.Lpopcount_low_nibble_mask(%rip), %ymm15

.Lvec_loop:
	vmovdqu	(%rsi), %ymm1

	vpand	%ymm15, %ymm1, %ymm2	/* low nibbles */
	vpsrlw	$4, %ymm1, %ymm3
	vpand	%ymm15, %ymm3, %ymm3	/* high nibbles */

	vpshufb	%ymm2, %ymm14, %ymm2	/* popcounts of low nibbles */
	vpshufb	%ymm3, %ymm14, %ymm3	/* popcounts of high nibbles */
	vpaddb	%ymm2, %ymm3, %ymm3	/* per-byte popcounts */

	vpsadbw	%ymm3, %ymm0, %ymm3	/* sum bytes in each 64-bit lane */
	vmovdqu	%ymm3, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lvec_loop

.Ltail:
	testq	%rdi, %rdi
	je	.Ldone

.Lscalar_loop:
	movq	(%rsi), %r8
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.Lstore_count

.Lcount_bits:
	incq	%r9
	leaq	-1(%r8), %r10
	andq	%r10, %r8
	jne	.Lcount_bits

.Lstore_count:
	movq	%r9, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align	5
.Lpopcount_nibble_lut:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lpopcount_low_nibble_mask:
	.fill	32, 1, 0x0f

	.section .note.GNU-stack,"",@progbits
