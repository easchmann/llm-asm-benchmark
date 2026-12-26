	.file	"popcount.S"
	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* System V: rdi = n, rsi = a, rdx = counts.
	   Registers used: rdi (remaining count), rsi/rdx (walking pointers),
	   rax (value), rcx (temp), r8-r11 (constants). Caller-saved only. */

	movabs	$0x5555555555555555, %r8	/* 1-bit pair mask */
	movabs	$0x3333333333333333, %r9	/* 2-bit nibble-pair mask */
	movabs	$0x0F0F0F0F0F0F0F0F, %r10	/* byte low nibbles */
	movabs	$0x0101010101010101, %r11	/* sum multiplier */

	test	%rdi, %rdi
	jle	.Lend

.Lloop:
	mov	(%rsi), %rax		/* v = a[i] */

	/* 2-bit counts */
	mov	%rax, %rcx
	shr	$1, %rcx
	and	%r8, %rcx
	sub	%rcx, %rax

	/* 4-bit counts */
	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rcx
	and	%r9, %rax
	add	%rcx, %rax

	/* 8-bit counts (one byte per input byte) */
	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	/* horizontal byte sum in the top byte */
	imul	%r11, %rax
	shr	$56, %rax

	mov	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jne	.Lloop

.Lend:
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
