	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	/* System V ABI: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
	testq	%rdx, %rdx
	jle	.Ldone

	.p2align 4
.Lkey_loop:
	movq	(%rcx), %r10		/* r10 = key                              */
	xorl	%r11d, %r11d		/* lo = 0                                 */
	movq	%rdi, %rax		/* hi = n                                 */

	.p2align 4
.Lsearch:
	cmpq	%r11, %rax		/* while (lo < hi)                        */
	jbe	.Lfound
	leaq	(%r11,%rax), %r9	/* r9 = lo + hi (cannot overflow)         */
	shrq	%r9			/* r9 = mid = (lo + hi) >> 1 (logical)    */
	cmpq	%r10, (%rsi,%r9,8)	/* flags: sorted[mid] - key               */
	jge	.Lhi			/* sorted[mid] >= key -> hi = mid         */
	leaq	1(%r9), %r11		/* lo = mid + 1                           */
	jmp	.Lsearch
.Lhi:
	movq	%r9, %rax		/* hi = mid                               */
	jmp	.Lsearch

.Lfound:
	movq	%r11, (%r8)		/* idx[i] = lo                            */
	addq	$8, %rcx		/* next key                               */
	addq	$8, %r8
	decq	%rdx
	jnz	.Lkey_loop

.Ldone:
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
