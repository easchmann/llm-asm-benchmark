/* popcount: counts set bits of each 64-bit element of a[] into counts[]
 *
 *   void popcount(long n, const unsigned long *a, long *counts)
 *     rdi = n, rsi = a, rdx = counts
 *
 * AVX2 nibble-LUT (vpshufb) + vpsadbw for the bulk, SWAR scalar tail.
 * No POPCNT / no AVX-512 used.
 */

	.section .rodata
	.align 32
.LC_mask:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.align 32
.LC_lut:				/* popcount of each nibble, per 128-bit lane */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

	.text
	.globl popcount
	.type popcount,@function
popcount:
	mov	%rdi, %rax		/* rax = n */
	test	%rax, %rax
	jle	.Lret			/* defensive: nothing to do */

	vmovdqa	.LC_mask(%rip), %ymm3	/* ymm3 = 0x0f... */
	vmovdqa	.LC_lut(%rip), %ymm4	/* ymm4 = nibble popcount table */
	vpxor	%xmm5, %xmm5, %xmm5	/* ymm5 = 0 */

	xor	%ecx, %ecx		/* i = 0 */
	mov	%rax, %r8
	and	$-8, %r8		/* r8 = n & ~7 */
	jz	.Lv4

	.align 16
.L8:
	vmovdqu	(%rsi,%rcx,8), %ymm0	/* a[i .. i+3] */
	vmovdqu	32(%rsi,%rcx,8), %ymm1	/* a[i+4 .. i+7] */

	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm3, %ymm0, %ymm0	/* low nibbles  */
	vpand	%ymm3, %ymm2, %ymm2	/* high nibbles */
	vpshufb	%ymm0, %ymm4, %ymm0
	vpshufb	%ymm2, %ymm4, %ymm2
	vpaddb	%ymm2, %ymm0, %ymm0	/* per-byte popcount (0..8) */
	vpsadbw	%ymm5, %ymm0, %ymm0	/* per-qword sums (0..64) */

	vpsrlw	$4, %ymm1, %ymm6
	vpand	%ymm3, %ymm1, %ymm1
	vpand	%ymm3, %ymm6, %ymm6
	vpshufb	%ymm1, %ymm4, %ymm1
	vpshufb	%ymm6, %ymm4, %ymm6
	vpaddb	%ymm6, %ymm1, %ymm1
	vpsadbw	%ymm5, %ymm1, %ymm1

	vmovdqu	%ymm0, (%rdx,%rcx,8)
	vmovdqu	%ymm1, 32(%rdx,%rcx,8)

	add	$8, %rcx
	cmp	%r8, %rcx
	jb	.L8

.Lv4:
	test	$4, %al			/* 4 or more elements left? */
	jz	.Ltail

	vmovdqu	(%rsi,%rcx,8), %ymm0
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm3, %ymm0, %ymm0
	vpand	%ymm3, %ymm2, %ymm2
	vpshufb	%ymm0, %ymm4, %ymm0
	vpshufb	%ymm2, %ymm4, %ymm2
	vpaddb	%ymm2, %ymm0, %ymm0
	vpsadbw	%ymm5, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rcx,8)
	add	$4, %rcx

.Ltail:
	cmp	%rax, %rcx
	jae	.Lend

	movabsq	$0x5555555555555555, %r11
	movabsq	$0x3333333333333333, %rdi
	movabsq	$0x0f0f0f0f0f0f0f0f, %r8

	.align 16
.Lt_loop:
	mov	(%rsi,%rcx,8), %r9	/* v */
	mov	%r9, %r10
	shr	$1, %r10
	and	%r11, %r10
	sub	%r10, %r9		/* v -= (v>>1) & 0x5555... */

	mov	%r9, %r10
	shr	$2, %r9
	and	%rdi, %r9
	and	%rdi, %r10
	add	%r10, %r9		/* v = (v&0x3333)+((v>>2)&0x3333) */

	mov	%r9, %r10
	shr	$4, %r10
	add	%r10, %r9
	and	%r8, %r9		/* v = (v+(v>>4)) & 0x0f0f... */

	mov	%r9, %r10		/* horizontal byte sum (max 64, no carry) */
	shr	$32, %r10
	add	%r10, %r9
	mov	%r9, %r10
	shr	$16, %r10
	add	%r10, %r9
	mov	%r9, %r10
	shr	$8, %r10
	add	%r10, %r9
	and	$0xff, %r9d

	mov	%r9, (%rdx,%rcx,8)
	inc	%rcx
	cmp	%rax, %rcx
	jb	.Lt_loop

.Lend:
	vzeroupper
.Lret:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
