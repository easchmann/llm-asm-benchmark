	.text
	.globl	lower_bound

lower_bound:
	/* %rdi : long n
	   %rsi : const long *sorted
	   %rdx : long q
	   %rcx : const long *keys
	   %r8  : long *idx */

	movq	%rdi, %r9		/* r9  = n */
	movq	%rsi, %r10		/* r10 = sorted */
	movq	%rdx, %r11		/* r11 = q */
	movq	%rcx, %rsi		/* rsi = keys */
	movq	%r8, %rdi		/* rdi = idx */

.L_keys_loop:
	movq	(%rsi), %rax		/* rax = key */

	xorq	%rcx, %rcx		/* rcx = lo = 0 */
	movq	%r9, %rdx		/* rdx = hi = n */

.L_binary_search:
	cmpq	%rdx, %rcx
	jae	.L_done_search		/* if (lo >= hi) done */

	leaq	(%rcx, %rdx), %r8
	shrq	$1, %r8			/* r8 = mid = (lo + hi) / 2 */

	/* Compare key (rax) with sorted[mid]:
	   rax - sorted[mid]; jle if key <= sorted[mid] (signed)  */
	cmpq	(%r10, %r8, 8), %rax
	jle	.L_upper		/* if sorted[mid] >= key: hi = mid */

	leaq	1(%r8), %rcx		/* else lo = mid + 1 */
	jmp	.L_binary_search

.L_upper:
	movq	%r8, %rdx		/* hi = mid */
	jmp	.L_binary_search

.L_done_search:
	movq	%rcx, (%rdi)		/* *idx = lo */

	addq	$8, %rsi		/* keys++ */
	addq	$8, %rdi		/* idx++ */
	decq	%r11			/* q-- */
	jnz	.L_keys_loop

	ret
