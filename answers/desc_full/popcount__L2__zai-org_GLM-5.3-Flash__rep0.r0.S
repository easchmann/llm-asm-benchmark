/* popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 *
 * Main loop processes 4 x uint64 with AVX2 (nibble-lookup popcount via
 * vpshufb, then vpsadbw against zero to accumulate the byte counts).
 * The final 1..3 elements are handled with a scalar SWAR popcount.
 * No other functions are called. Fits SSE4.2-era AVX2, no AVX-512.
 */
	.text
	.globl popcount
	.type  popcount, @function
popcount:
	/* Load constants:
	   ymm1 = popcount lookup table for nibbles 0..15
	   ymm2 = 0x0f nibble isolation mask
	   ymm4 = zero */
	vmovdqa   .Lpop(%rip),  %ymm1
	vmovdqa   .Lmask(%rip), %ymm2
	vpxor     %ymm4, %ymm4, %ymm4

	cmpq      $4, %rdi
	jb        .Ltail

.Lloop:
	/* Load 4 uint64 values */
	vmovdqu   (%rsi), %ymm0

	/* Low nibbles of each byte */
	vpand     %ymm2, %ymm0, %ymm3

	/* High nibbles: shift words right by 4, then mask with 0x0f.
	   (Within each 16-bit word the shifted-out high byte would carry
	   into the low byte, but the 0x0f mask removes those bits.) */
	vpsrlw    $4, %ymm0, %ymm0
	vpand     %ymm2, %ymm0, %ymm0

	/* Look up popcount of each nibble */
	vpshufb   %ymm1, %ymm3, %ymm3
	vpshufb   %ymm1, %ymm0, %ymm0

	/* Add nibble counts -> per-byte popcounts (each byte is 0..8) */
	vpaddb    %ymm0, %ymm3, %ymm3

	/* Sum groups of 8 bytes -> per-uint64 popcount (each <= 64) */
	vpsadbw   %ymm4, %ymm3, %ymm3

	/* Store the four 64-bit popcounts directly into counts[] */
	vmovdqu   %ymm3, (%rdx)

	addq      $32, %rsi
	addq      $32, %rdx
	subq      $4, %rdi
	cmpq      $4, %rdi
	jae       .Lloop

.Ltail:
	testq     %rdi, %rdi
	jz        .Ldone

.Ltloop:
	/* Scalar SWAR popcount of the remaining 64-bit words */
	movq      (%rsi), %rax

	movq      %rax, %rcx
	shrq      $1, %rcx
	movabsq   $0x5555555555555555, %r8
	andq      %r8, %rcx
	subq      %rcx, %rax           /* 2-bit pair sums */

	movabsq   $0x3333333333333333, %r8
	movq      %rax, %rcx
	shrq      $2, %rcx
	andq      %r8, %rax
	andq      %r8, %rcx
	addq      %rcx, %rax           /* 4-bit nibble sums */

	movq      %rax, %rcx
	shrq      $4, %rcx
	addq      %rcx, %rax
	movabsq   $0x0f0f0f0f0f0f0f0f, %r8
	andq      %r8, %rax            /* per-byte sums (0..8) */

	movabsq   $0x0101010101010101, %r8
	imulq     %r8, %rax            /* sum all bytes into top byte */
	shrq      $56, %rax            /* total popcount */

	movq      %rax, (%rdx)

	addq      $8, %rsi
	addq      $8, %rdx
	decq      %rdi
	jnz       .Ltloop

.Ldone:
	vzeroupper
	ret
	.size popcount, .-popcount

	.section .rodata
	.align 32
	/* popcount of each nibble 0..15, repeated in every 128-bit lane */
.Lpop:
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	/* 0x0f in every byte */
.Lmask:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.section .note.GNU-stack,"",@progbits
