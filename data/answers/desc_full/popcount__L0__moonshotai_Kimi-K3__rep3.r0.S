/* void popcount(long n, const unsigned long *a, long *counts)
   System V AMD64: rdi = n, rsi = a, rdx = counts
   AVX2 nibble-lookup kernel (4 qwords/iter) + scalar popcnt tail. */

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	cmpq	$4, %rdi
	jl	.Ltail_entry

	vmovdqu	.LCmask(%rip), %ymm4	/* 0x0f in every byte            */
	vmovdqu	.LClut(%rip), %ymm5	/* popcount of nibble 0..15 (x2 lanes) */
	vpxor	%xmm3, %xmm3, %ymm3	/* zero, for vpsadbw             */
	movq	%rdi, %rcx
	shrq	$2, %rcx		/* number of 4-element blocks    */

	.p2align 4
.Lloop4:
	vmovdqu	(%rsi), %ymm0		/* load 4 x 64-bit inputs        */
	vpsrlw	$4, %ymm0, %ymm1	/* shift nibbles down            */
	vpand	%ymm4, %ymm0, %ymm0	/* low nibbles                   */
	vpand	%ymm4, %ymm1, %ymm1	/* high nibbles                  */
	vpshufb	%ymm0, %ymm5, %ymm0	/* per-byte popcount (low nib.)  */
	vpshufb	%ymm1, %ymm5, %ymm1	/* per-byte popcount (high nib.) */
	vpaddb	%ymm1, %ymm0, %ymm0	/* per-byte bit counts           */
	vpsadbw	%ymm3, %ymm0, %ymm0	/* sum each 8-byte group -> 4 qwords */
	vmovdqu	%ymm0, (%rdx)		/* store 4 x 64-bit counts       */
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lloop4

	andl	$3, %edi		/* elements remaining (0..3)     */
.Ltail_entry:
	testq	%rdi, %rdi
	je	.Ldone
	.p2align 4
.Ltail:
	popcntq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align 5
.LCmask:
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
.LClut:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
