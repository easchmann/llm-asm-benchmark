/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Per key: find the first index whose sorted value is >= key.
 *
 * Each search keeps the invariant  0 <= lo <= hi <= n,
 * "all i < lo have sorted[i] < key", "all i >= hi have sorted[i] >= key",
 * so the answer always lies in [lo, hi).
 *
 * Phase 1 (AVX2): while hi - lo >= 8, load the 4-long window starting at
 *   w = lo + ((hi - lo) / 2) rounded down to a multiple of 4
 * and compare all four longs against the broadcast key with one vpcmpgtq.
 *   - all four <  key  ->  lo = w + 4
 *   - all four >= key  ->  hi = w
 *   - mixed            ->  the answer is exactly w + k (k = 1,2,3); store it.
 * The window is always fully inside [lo, hi) (since w + 4 <= hiff(hi-lo) / 2 + 4 <= hi),
 * so no out-of-bounds read occurs.
 *
 * Phase 2 (scalar): hi - lo <= 7, ordinary binary search (also handles n < 8).
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	.cfi_startproc
	.cfi_def_cfa_offset 8
	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset %rbx, -16
	pushq	%r12
	.cfi_def_cfa_offset 24
	.cfi_offset %r12, -24
	pushq	%r13
	.cfi_def_cfa_offset 32
	.cfi_offset %r13, -32

	movq	%rdi, %rbx		/* rbx = n (constant)              */
	movq	%rcx, %r12		/* r12 = keys cursor               */
	movq	%r8, %r13		/* r13 = idx cursor                */
	/* rsi = sorted base (never overwritten), rdx = query counter */

	testq	%rdx, %rdx
	jle	.Ldone

	.p2align 4
.Lquery:
	movq	(%r12), %r9		/* r9 = key (scalar)               */
	vpbroadcastq	(%r12), %ymm0	/* ymm0 = key, key, key, key    */

	xorl	%edi, %edi		/* lo = 0                          */
	movq	%rbx, %r10		/* hi = n                          */

	.p2align 4
.Lvec:					/* vector window phase             */
	movq	%r10, %rax
	subq	%rdi, %rax		/* d = hi - lo >= 0                */
	cmpq	$8, %rax
	jb	.Lscalar		/* d < 8  ->  scalar tail          */

	shrq	$1, %rax		/* mid offset = d / 2              */
	andq	$-4, %rax		/* w off: round down to mult. of 4 */
	leaq	(%rdi,%rax), %r11	/* w = lo + w off, w + 4 <= hi     */

	vmovdqu	(%rsi,%r11,8), %ymm1	/* sorted[w .. w+3]             */
	vpcmpgtq %ymm1, %ymm0, %ymm2	/* lane j all-ones iff sorted[w+j] < key */
	vpmovmskb %ymm2, %eax		/* bits 8j..8j+7 <-> lane j      */

	testl	%eax, %eax
	jz	.Lall_ge		/* all four >= key  ->  hi = w     */
	cmpl	$-1, %eax
	je	.Lall_lt		/* all four <  key  ->  lo = w + 4 */

	/* mixed: mask is 0x000000FF / 0x0000FFFF / 0x00FFFFFF */
	movl	%eax, %ecx
	notl	%ecx
	bsfl	%ecx, %ecx		/* first zero byte-block index * 8 */
	shrl	$3, %ecx		/* k in {1,2,3}                    */
	leaq	(%r11,%rcx), %rdi	/* answer = w + k                  */
	jmp	.Lstore

.Lall_ge:
	movq	%r11, %r10		/* hi = w   (strict progress)      */
	jmp	.Lvec

.Lall_lt:
	leaq	4(%r11), %rdi		/* lo = w + 4 (strict progress)    */
	jmp	.Lvec

	.p2align 4
.Lscalar:				/* scalar tail (also n < 8 case)   */
	cmpq	%r10, %rdi		/* lo < hi ?                       */
	jge	.Lstore			/* lo == hi -> answer found        */
	movq	%r10, %rax
	subq	%rdi, %rax		/* hi - lo                         */
	shrq	$1, %rax
	addq	%rdi, %rax		/* mid = lo + (hi - lo) / 2        */
	movq	(%rsi,%rax,8), %rcx	/* sorted[mid]                     */
	cmpq	%r9, %rcx		/* sorted[mid] - key (signed)      */
	jge	.Lhi
	leaq	1(%rax), %rdi		/* sorted[mid] < key: lo = mid + 1 */
	jmp	.Lscalar
.Lhi:
	movq	%rax, %r10		/* else:            hi = mid       */
	jmp	.Lscalar

.Lstore:
	movq	%rdi, (%r13)		/* idx[t] = lo                     */
	addq	$8, %r12
	addq	$8, %r13
	decq	%rdx
	jne	.Lquery

.Ldone:
	vzeroupper			/* avoid SSE/AVX transition penalty */
	popq	%r13
	.cfi_def_cfa_offset 24
	popq	%r12
	.cfi_def_cfa_offset 16
	popq	%rbx
	.cfi_def_cfa_offset 8
	ret
	.cfi_endproc
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
