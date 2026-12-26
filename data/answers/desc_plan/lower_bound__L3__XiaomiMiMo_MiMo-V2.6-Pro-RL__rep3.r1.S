/* lower_bound(long n, const long *sorted, long q,
 *             const long *keys, long *idx)
 *
 * System V AMD64:  rdi = n,  rsi = sorted,  rdx = q,
 *                  rcx = keys,  r8 = idx
 *
 * For every key, position p of the first element of sorted that is
 * not smaller than the key (n if there is none) is written to idx.
 *
 * STL style lower-bound binary search:
 *
 *     lo = 0;  len = n;
 *     while (len > 0) {
 *         half = (unsigned long)len >> 1;
 *         mid  = lo + half;
 *         if (sorted[mid] < key) { lo = mid + 1;  len = len - half - 1; }
 *         else                   { len = half; }
 *     }
 *     answer = lo;
 *
 * The new len is <= floor(len/2), so len becomes 0 after exactly
 * T = bitlen(n) rounds (n >= 1 makes bsr well defined).
 *
 * The search is vectorised over 4 keys (one binary search per 64 bit
 * lane of a YMM register), using AVX2 vpgatherqq for the per-lane
 * loads; the remaining (q mod 4) keys are searched in scalar code.
 *
 * AT&T operand reminders used below:
 *   vpcmpgtq %a, %b, %d    ->  d = (b > a)   per qword
 *   vpsubq   %a, %b, %d    ->  d = b - a
 *   vpgatherqq %mask, (base,idx,8), %d ; mask is destroyed by the gather
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align 4
lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* rbx = n                    */
	movq	%rsi, %rbp		/* rbp = sorted (base only)   */
	movq	%rcx, %r12		/* r12 = keys cursor          */
	movq	%r8,  %r13		/* r13 = idx cursor           */
	movq	%rdx, %r14		/* r14 = keys still to do     */

	bsrq	%rbx, %rax		/* n >= 1 => defined          */
	leaq	1(%rax), %r15		/* r15 = T = bitlen(n) rounds */

	/* constant vectors */
	vpxor		%ymm10, %ymm10, %ymm10		/* zero               */
	vpcmpeqq	%ymm13, %ymm13, %ymm13		/* all ones           */
	movq		$1, %rax
	vmovq		%rax, %xmm14
	vpbroadcastq	%xmm14, %ymm12			/* {1,1,1,1}          */

	.p2align 4
.Lvec_test:
	cmpq	$4, %r14
	jb	.Ltail				/* fewer than 4 keys left */

	vmovdqu	(%r12), %ymm0			/* ymm0 = 4 keys        */
	vpxor	%ymm1, %ymm1, %ymm1		/* ymm1 = lo = 0        */
	vmovq	%rbx, %xmm14
	vpbroadcastq	%xmm14, %ymm2		/* ymm2 = len = n       */

	movq	%r15, %rax			/* round counter = T    */
	.p2align 4
.Lvec_round:
	vpsrlq	$1, %ymm2, %ymm3		/* half = (u64)len >> 1 */
	vpaddq	%ymm3, %ymm1, %ymm4		/* mid  = lo + half     */
	vpcmpgtq %ymm10, %ymm2, %ymm8		/* active = (len > 0)   */
	vpand	%ymm4, %ymm8, %ymm5		/* safe index (0 when through) */
	vmovdqa	%ymm13, %ymm9			/* gather mask is clobbered    */
	vpgatherqq %ymm9, (%rbp,%ymm5,8), %ymm6	/* ymm6 = sorted[safe]  */
	vpcmpgtq %ymm6, %ymm0, %ymm7		/* val < key            */
	vpand	%ymm7, %ymm8, %ymm7		/* take = active && val < key  */

	/* lo = take ? mid + 1 : lo                                     */
	vpaddq	%ymm3, %ymm12, %ymm8		/* half + 1             */
	vpand	%ymm7, %ymm8, %ymm8		/* 0 where not taking   */
	vpaddq	%ymm8, %ymm1, %ymm1		/* updated lo           */

	/* len = take ? len - half - 1 : half                           */
	vpsubq	%ymm3, %ymm2, %ymm9		/* len - half           */
	vpsubq	%ymm12, %ymm9, %ymm9		/* len - half - 1       */
	vpand	%ymm7, %ymm9, %ymm9		/* keep on take lanes   */
	vpxor	%ymm7, %ymm13, %ymm7		/* ~take masks          */
	vpand	%ymm7, %ymm3, %ymm7		/* half on !take lanes  */
	vpor	%ymm7, %ymm9, %ymm2		/* updated len          */

	decq	%rax
	jnz	.Lvec_round

	vmovdqu	%ymm1, (%r13)			/* write 4 answers      */
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14
	jmp	.Lvec_test

	.p2align 4
.Ltail:
	testq	%r14, %r14
	jz	.Ldone
.Ltail_key:
	movq	(%r12), %rax			/* key                  */
	xorl	%ecx, %ecx			/* lo  = 0              */
	movq	%rbx, %rdx			/* len = n              */
.Ltail_round:
	testq	%rdx, %rdx
	jz	.Ltail_store			/* len == 0 => answer   */
	movq	%rdx, %rsi
	shrq	$1, %rsi			/* half = len >> 1      */
	leaq	(%rcx,%rsi), %rdi		/* mid  = lo + half     */
	movq	(%rbp,%rdi,8), %r9		/* val  = sorted[mid]   */
	cmpq	%rax, %r9			/* val ? key            */
	jge	.Ltail_keep			/* val >= key: len=half */
	leaq	1(%rdi), %rcx			/* lo   = mid + 1       */
	movq	%rdx, %r10
	subq	%rsi, %r10			/* len - half           */
	decq	%r10				/* len - half - 1       */
	movq	%r10, %rdx
	jmp	.Ltail_round
.Ltail_keep:
	movq	%rsi, %rdx			/* len = half           */
	jmp	.Ltail_round
.Ltail_store:
	movq	%rcx, (%r13)			/* idx = lo             */
	addq	$8, %r12
	addq	$8, %r13
	decq	%r14
	jnz	.Ltail_key

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
