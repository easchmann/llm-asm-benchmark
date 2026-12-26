/* popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 *
 * Main loop processes 4 x uint64 per iteration with AVX2, using a pure
 * SWAR popcount in each 64-bit lane (the same shift/mask/add pipeline as
 * the scalar version, done lane-wise):
 *
 *   x = x - ((x >> 1) & 0x5555555555555555)          2-bit sums
 *   x = (x & 0x3333333333333333)
 *       + ((x >> 2) & 0x3333333333333333)            nibble sums
 *   x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f          per-byte sums (0..8)
 *   vpsadbw against zero                             per-uint64 popcount
 *
 * The 0x55/0x33/0x0f masks are built in registers from immediates, so no
 * constant pool is needed.  The final 1..3 elements are handled with a
 * scalar 64-bit SWAR popcount.  No other functions are called, no
 * AVX-512.
 */
	.text
	.globl popcount
	.type  popcount, @function
popcount:
	/* Build the byte-replicated masks in vector registers */
	movabsq   $0x5555555555555555, %rax
	vmovq     %rax, %xmm4
	vpbroadcastq %xmm4, %ymm4              /* 0x55 in every byte */

	movabsq   $0x3333333333333333, %rax
	vmovq     %rax, %xmm5
	vpbroadcastq %xmm5, %ymm5            /* 0x33 in every byte */

	movabsq   $0x0f0f0f0f0f0f0f0f, %rax
	vmovq     %rax, %xmm6
	vpbroadcastq %xmm6, %ymm6            /* 0x0f in every byte */

	vpxor     %ymm7, %ymm7, %ymm7        /* zero */

	cmpq      $4, %rdi
	jb        .Ltail

.Lloop:
	/* Load 4 uint64 values */
	vmovdqu   (%rsi), %ymm0

	/* 2-bit sums: x - ((x>>1) & 0x5555...) */
	vpsrlq    $1, %ymm0, %ymm1
	vpand     %ymm4, %ymm1, %ymm1
	vpsubq    %ymm1, %ymm0, %ymm0

	/* nibble sums: (x & 0x3333...) + ((x>>2) & 0x3333...) */
	vpsrlq    $2, %ymm0, %ymm1
	vpand     %ymm5, %ymm0, %ymm2
	vpand     %ymm5, %ymm1, %ymm1
	vpaddq    %ymm1, %ymm2, %ymm2

	/* per-byte sums: (x + (x>>4)) & 0x0f0f...  (bytes <= 8, no carries) */
	vpsrlq    $4, %ymm2, %ymm1
	vpaddq    %ymm1, %ymm2, %ymm2
	vpand     %ymm6, %ymm2, %ymm2

	/* Sum groups of 8 bytes -> per-uint64 popcount (each <= 64) */
	vpsadbw   %ymm7, %ymm2, %ymm2

	/* Store the four 64-bit popcounts directly into counts[] */
	vmovdqu   %ymm2, (%rdx)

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

	.section .note.GNU-stack,"",@progbits
