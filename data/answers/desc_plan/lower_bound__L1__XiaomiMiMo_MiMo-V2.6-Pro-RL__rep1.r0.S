/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * x86-64 System V:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every query k:
 *   idx[k] = smallest i in [0,n] with i == n || sorted[i] >= keys[k]
 *
 * The sorted array is shared, so each query needs its own binary search;
 * four queries advance in lock-step over `sorted` using the 4 int64 lanes
 * of a YMM register (AVX2 gathers for the indexed reads).  The remaining
 * (q mod 4) queries are finished with one scalar binary search each.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	movq	%rcx, %r9		/* r9  = cursor over keys           */
	movq	%r8, %r10		/* r10 = cursor over idx            */
	movq	%rdx, %r11		/* r11 = q                          */
	shrq	$2, %r11		/* r11 = q / 4  (vector groups)     */
	andl	$3, %edx		/* rdx = q % 4  (scalar tail)       */
	movl	%edx, %ecx		/* rcx = remaining tail queries     */

	testq	%r11, %r11
	jz	.L_tail

	/* ymm9 = 4 lanes of int64 value 1  (for mid + 1) */
	vpcmpeqd	%ymm9, %ymm9, %ymm9
	vpsrlq	$63, %ymm9, %ymm9

	/* ---- one block of 4 queries ------------------------------------ */
.L_block:
	vmovdqu	(%r9), %ymm0		/* ymm0 = 4 query keys              */
	vpxor	%ymm1, %ymm1, %ymm1	/* ymm1 = lo = 0                    */
	vmovq	%rdi, %xmm2
	vpbroadcastq	%xmm2, %ymm2	/* ymm2 = hi = n                    */

	/* ---- 4-lane binary search -------------------------------------- */
.L_search:
	vpcmpgtq	%ymm1, %ymm2, %ymm6	/* ymm6 = active = (hi > lo)    */
	vptest	%ymm6, %ymm6
	jz	.L_store

	/* mid = lo + ((hi - lo) >> 1)   (unsigned shift, no overflow)      */
	vpsubq	%ymm1, %ymm2, %ymm3	/* hi - lo                       */
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3	/* ymm3 = mid                    */

	/* gather sorted[mid] ; the mask register is clobbered by the gather */
	vmovdqa	%ymm6, %ymm8
	vpgatherqq	%ymm8, (%rsi,%ymm3,8), %ymm4	/* ymm4 = sorted[mid]    */

	/* A = (key > sorted[mid])  ==  (sorted[mid] < key)                 */
	vpcmpgtq	%ymm4, %ymm0, %ymm5
	vpand	%ymm6, %ymm5, %ymm7	/* NEWLO = active & A            */
	vpandn	%ymm6, %ymm5, %ymm8	/* NEWHI = active & ~A           */

	/* lo := (lo & ~NEWLO) | ((mid + 1) & NEWLO)                      */
	vpaddq	%ymm9, %ymm3, %ymm4	/* mid + 1                       */
	vpand	%ymm7, %ymm4, %ymm4	/* (mid + 1) & NEWLO             */
	vpandn	%ymm1, %ymm7, %ymm5	/* lo & ~NEWLO                   */
	vpor	%ymm4, %ymm5, %ymm1	/* ymm1 = new lo                 */

	/* hi := (hi & ~NEWHI) | (mid & NEWHI)                            */
	vpand	%ymm8, %ymm3, %ymm4	/* mid & NEWHI                   */
	vpandn	%ymm2, %ymm8, %ymm5	/* hi & ~NEWHI                   */
	vpor	%ymm4, %ymm5, %ymm2	/* ymm2 = new hi                 */

	jmp	.L_search

.L_store:
	vmovdqu	%ymm1, (%r10)		/* idx[i..i+3] = lo (= hi)        */
	addq	$32, %r9
	addq	$32, %r10
	decq	%r11
	jnz	.L_block

	/* ---- scalar tail: q % 4 queries -------------------------------- */
.L_tail:
	testq	%rcx, %rcx
	jz	.L_done

.L_tail_loop:
	movq	(%r9), %rdx		/* key                            */
	addq	$8, %r9			/* rdx = key, keys cursor advances */
	xorl	%eax, %eax		/* lo = 0                         */
	movq	%rdi, %r8		/* hi = n                         */

.L_ts:
	cmpq	%rax, %r8
	je	.L_ts_done		/* lo == hi -> finished           */
	movq	%r8, %r11		/* mid = lo + ((hi - lo) >> 1)    */
	subq	%rax, %r11
	shrq	$1, %r11
	addq	%rax, %r11
	cmpq	%rdx, (%rsi,%r11,8)	/* sorted[mid] - key              */
	jl	.L_ts_lt		/* sorted[mid] < key ?            */
	movq	%r11, %r8		/* hi = mid                       */
	jmp	.L_ts
.L_ts_lt:
	leaq	1(%r11), %rax		/* lo = mid + 1                   */
	jmp	.L_ts

.L_ts_done:
	movq	%rax, (%r10)		/* idx[t] = answer                */
	addq	$8, %r10
	decq	%rcx
	jnz	.L_tail_loop

.L_done:
	vzeroupper
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
