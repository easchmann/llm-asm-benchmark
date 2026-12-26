/*
 * popcount: counts[i] = number of 1-bits in a[i], for i = 0 .. n-1
 *
 * System V AMD64: n = rdi, a = rsi, counts = rdx
 * Uses only caller-saved registers; makes no calls.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movabs	$0x5555555555555555, %r8   /* mask for 2-bit lane counts  */
	movabs	$0x3333333333333333, %r9   /* mask for 4-bit lane counts  */
	movabs	$0x0F0F0F0F0F0F0F0F, %r10  /* mask for 8-bit lane counts  */
	movabs	$0x0101010101010101, %r11  /* horizontal-sum multiplier   */

.Lloop:
	movq	(%rsi), %rax           /* v = a[i]                        */

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax             /* v = v - ((v >> 1) & 0x55...)    */

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax             /* v = (v & 0x33...) + ((v>>2)&...)*/

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax             /* v = (v + (v >> 4)) & 0x0F...    */

	imulq	%r11, %rax             /* low 64 bits; rdx is preserved   */
	shrq	$56, %rax              /* total = top byte                */

	movq	%rax, (%rdx)           /* counts[i] = total               */

	addq	$8, %rsi               /* next a[i]                       */
	addq	$8, %rdx               /* next counts[i]                  */
	decq	%rdi                   /* n--                             */
	jg	.Lloop

	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
