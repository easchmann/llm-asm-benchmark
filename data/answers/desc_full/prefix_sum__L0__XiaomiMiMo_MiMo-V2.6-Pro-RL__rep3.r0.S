``asm
/* prefix_sum(n, a, out) — inclusive prefix sum of 64-bit signed values.
 *
 * ABI:   rdi = n, rsi = const long *a, rdx = long *out  (System V x86-64)
 *
 * Algorithm:
 *   Vector body (AVX2) processes 4 elements at a time.  For a block
 *   x = [x0 x1 x2 x3] the inclusive prefix inside the block is
 *
 *        y = x + shift_down_1(x) = [x0, x0+x1, x1+x2, x2+x3]
 *        p = y + shift_down_2(y) = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 *   (shift_down_k = move every qword to a slot k positions higher).
 *
 *   The running total is kept broadcast in all lanes of ymm7:
 *        out_block = p + total
 *        total     = total + p3          (p3 = sum of the block)
 *   so the loop-carried dependency is only one 1-cycle add per block.
 *
 *   The remaining 0..3 elements are finished by a scalar tail.
 */

	.text
	.p2align 4
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* rdi = n, rsi = a, rdx = out */
	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdi, %r8		/* r8 = n */
	shr	$2, %r8			/* number of full 4-element blocks   */
	xor	%ecx, %ecx		/* i = 0                              */
	vpxor	%ymm7, %ymm7, %ymm7	/* running total broadcast over ymm7  */

	test	%r8, %r8
	je	.Ltail_setup

	vmovdqu	.Lmask1(%rip), %ymm9	/* [ 0, -1, -1, -1] */
	vmovdqu	.Lmask2(%rip), %ymm10	/* [ 0,  0, -1, -1] */

	.p2align 4
.Lloop:
	vmovdqu	(%rsi,%rcx,8), %ymm0		/* x = [x0 x1 x2 x3]            */
	vpermq	$0x90, %ymm0, %ymm1		/* [x0 x0 x1 x2]                */
	vpand	%ymm9, %ymm1, %ymm1		/* [ 0 x0 x1 x2]                */
	vpaddq	%ymm0, %ymm1, %ymm2		/* y = x + shift_down_1(x)      */
	vpermq	$0x40, %ymm2, %ymm3		/* [y0 y0 y0 y1]                */
	vpand	%ymm10, %ymm3, %ymm3		/* [ 0  0 y0 y1]                */
	vpaddq	%ymm2, %ymm3, %ymm6		/* p = y + shift_down_2(y)      */
	vpaddq	%ymm6, %ymm7, %ymm4		/* out = p + total              */
	vpermq	$0xFF, %ymm6, %ymm5		/* broadcast p3 = sum of block  */
	vpaddq	%ymm5, %ymm7, %ymm7		/* total += sum of block        */
	vmovdqu	%ymm4, (%rdx,%rcx,8)

	add	$4, %rcx
	dec	%r8
	jnz	.Lloop

.Ltail_setup:
	cmp	%rdi, %rcx
	jge	.Ldone
	vmovq	%xmm7, %rax		/* rax = running total (s)      */

	.p2align 4
.Ltail:
	add	(%rsi,%rcx,8), %rax
	mov	%rax, (%rdx,%rcx,8)
	add	$1, %rcx
	cmp	%rdi, %rcx
	jl	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section .rodata
	.p2align 5
.Lmask1:
	.quad	0x0000000000000000, 0xffffffffffffffff
	.quad	0xffffffffffffffff, 0xffffffffffffffff
.Lmask2:
	.quad	0x0000000000000000, 0x0000000000000000
	.quad	0xffffffffffffffff, 0xffffffffffffffff

	.section .note.GNU-stack,"",@progbits
``
