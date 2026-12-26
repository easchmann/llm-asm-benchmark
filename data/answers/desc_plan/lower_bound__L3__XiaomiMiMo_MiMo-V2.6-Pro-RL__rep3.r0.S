/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key the classic STL lower-bound binary search is used:
 *
 *     lo = 0, len = n
 *     while (len > 0) {
 *         half = (unsigned long)len >> 1;
 *         mid  = lo + half;
 *         if (sorted[mid] < key) { lo = mid + 1; len = len - half - 1; }
 *         else                    { len = half; }
 *     }
 *     ans = lo;
 *
 * Since len_new <= floor(len/2) always, len becomes 0 after at most
 * T = bitlen(n) rounds, so exactly T rounds are executed (words in active
 * lanes are always mid in [0,n-1]; lanes that already finished are forced to
 * index 0, which is legal because n >= 1).
 *
 * The search is vectorised across keys with AVX2 YMM (4 keys / vector).
 *
 * Instruction operand notes (AT&T order is the reverse of Intel's):
 *   vpcmpgtq  %a, %b, %d      ->  d = (b > a)   (signed, per qword)
 *   vpsubq    %a, %b, %d      ->  d = b - a
 *   vpgatherqq%mask,memory,%d ->  d = mask ? *mem : 0 ; mask is clobbered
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

	movq	%rdi, %rbx		/* rbx = n                       */
	movq	%rsi, %rbp		/* rbp = sorted (base, never moves) */
	movq	%rcx, %r12		/* r12 = keys cursor             */
	movq	%r8,  %r13		/* r13 = idx cursor              */
	movq	%rdx, %r14		/* r14 = keys still to process   */

	bsrq	%rbx, %rax		/* rax = index of highest bit of n */
	leaq	1(%rax), %r15		/* r15 = T = bitlen(n) rounds    */

	/* constant vectors */
	vpxor		%ymm10, %ymm10, %ymm10	/* ymm10 = 0                  */
	vpcmpeqq	%ymm9,  %ymm9,  %ymm9	/* ymm9  = all-ones           */
	vmovdqa		%ymm9,  %ymm11		/* ymm11 = all-ones constant  */
	movq		$1, %rax
	vmovq		%rax, %xmm13
	vpbroadcastq	%xmm13, %ymm12		/* ymm12 = {1,1,1,1}          */

	.p2align 4
.Lvec_test:
	cmpq	$4, %r14
	jb	.Ltail			/* < 4 keys left -> scalar tail */

	vmovdqu	(%r12), %ymm0		/* ymm0 = 4 keys                    */
	vpxor	%ymm1, %ymm1, %ymm1	/* ymm1 = lo = 0                    */
	vmovq	%rbx, %xmm13
	vpbroadcastq	%xmm13, %ymm2	/* ymm2 = len = n                   */

	movq	%r15, %rax		/* round counter = T                */
	.p2align 4
.Lvec_round:
	vpsrlq	$1, %ymm2, %ymm3		/* half = len >> 1            */
	vpaddq	%ymm3, %ymm1, %ymm4		/* mid = lo + half            */
	vpcmpgtq %ymm10, %ymm2, %ymm13		/* ymm13 = (len > 0) (active) */
	vpand	 %ymm4, %ymm13, %ymm5		/* active ? mid : 0 (safe)    */
	vpcmpeqq %ymm9, %ymm9, %ymm9		/* gather clobbers mask       */
	vpgatherqq %ymm9, (%rbp,%ymm5,8), %ymm	/* ymm6 = sorted[safe index] */
	vpcmpgtq %ymm6, %ymm0, %ymm7		/* ymm7 = (key > val)         */
	vpand	 %ymm7, %ymm13, %ymm7		/* take = active && val < key */
	vpand	 %ymm7, %ymm12, %ymm13		/* take ? 1 : 0               */
	vpaddq	 %ymm13, %ymm1, %ymm1		/* lo += step                 */
	vpsubq	 %ymm3, %ymm2, %ymm14		/* len - half                 */
	vpsubq	 %ymm12, %ymm14, %ymm14		/* len - half - 1             */
	vpand	 %ymm7, %ymm14, %ymm14		/* keep it where take         */
	vpxor	 %ymm7, %ymm11, %ymm13		/* ~take                      */
	vpand	 %ymm3, %ymm13, %ymm13		/* half where !take           */
	vpor	 %ymm13, %ymm14, %ymm2		/* new len                    */
	decq	%rax
	jnz	.Lvec_round

	vmovdqu	%ymm1, (%r13)			/* store 4 answers            */
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14
	jmp	.Lvec_test

	.p2align 4
.Ltail:
	testq	%r14, %r14
	jz	.Ldone
.Ltail_key:
	movq	(%r12), %rax			/* key                        */
	xorq	%rcx, %rcx			/* lo = 0                     */
	movq	%rbx, %rdx			/* len = n                    */
.Ltail_round:
	testq	%rdx, %rdx
	jz	.Ltail_store			/* len == 0 -> ready          */
	movq	%rdx, %rsi
	shrq	$1, %rsi			/* half = len >> 1            */
	movq	%rcx, %rdi
	addq	%rsi, %rdi			/* mid = lo + half            */
	movq	(%rbp,%rdi,8), %r9		/* val = sorted[mid]          */
	cmpq	%rax, %r9			/* val ? key                  */
	jge	.Ltail_keep			/* val >= key -> len = half   */
	leaq	1(%rdi), %rcx			/* lo = mid + 1               */
	movq	%rdx, %r10
	subq	%rsi, %r10
	decq	%r10				/* len = len - half - 1       */
	movq	%r10, %rdx
	jmp	.Ltail_round
.Ltail_keep:
	movq	%rsi, %rdx			/* len = half                 */
	jmp	.Ltail_round
.Ltail_store:
	movq	%rcx, (%r13)			/* idx = lo                   */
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
