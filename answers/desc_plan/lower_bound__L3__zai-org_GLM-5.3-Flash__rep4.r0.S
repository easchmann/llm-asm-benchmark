/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Vectorized across the keys: 4 keys per ymm, all lanes run the same
 * branchless binary search over `sorted` (idx fetched with vpgatherqq).
 *
 * SysV entry: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 */
	.section .rodata
	.align 32
.Liota:
	.quad 0, 1, 2, 3

	.text
	.globl lower_bound
	.type  lower_bound, @function
lower_bound:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov  %rdi, %r14			/* r14 = n */
	mov  %rdx, %r13			/* r13 = remaining key count */
	mov  %rcx, %rbx			/* rbx = keys cursor */
	mov  %r8,  %r12			/* r12 = idx cursor  */
	/* rsi = sorted base, kept */

	/* inner-loop trip count k = bitlength(n) = floor(log2 n) + 1 */
	bsr  %r14, %r15
	inc  %r15

	vmovq      %r14, %xmm0
	vpbroadcastq %xmm0, %ymm8	/* ymm8 = broadcast n  (block init, kept) */
	lea  -1(%r14), %rax
	vmovq      %rax, %xmm0
	vpbroadcastq %xmm0, %ymm9	/* ymm9 = broadcast n-1 (clamp bound)    */
	mov  $1, %rax
	vmovq      %rax, %xmm0
	vpbroadcastq %xmm0, %ymm10	/* ymm10 = vector of 1s                  */
	vpcmpeqd %ymm11, %ymm11, %ymm11	/* ymm11 = all-ones (gather mask: top
					   bit of each dword lane must be set) */
	vmovdqu .Liota(%rip), %ymm12	/* ymm12 = iota {0,1,2,3} (tail mask)    */

.Louter:
	cmp  $4, %r13
	jae  .Lfull

	/* tail block: 1..3 keys remain */
	vmovq      %r13, %xmm0
	vpbroadcastq %xmm0, %ymm7
	vpcmpgtq   %ymm12, %ymm7, %ymm13 /* lane i active iff r13 > i */
	vpmaskmovq (%rbx), %ymm13, %ymm0 /* masked key load */
	movl $1, %r11d			/* tail-store mode */
	xorl %r13d, %r13d		/* this is the last block */
	jmp  .Linit

.Lfull:
	vmovdqu (%rbx), %ymm0		/* full 4-key block */
	add  $32, %rbx
	add  $32, %r12
	sub  $4, %r13
	xorl %r11d, %r11d

.Linit:
	vpxor  %ymm1, %ymm1, %ymm1	/* lo = 0 */
	vmovdqa %ymm8,  %ymm2		/* hi = n */
	mov  %r15, %r10			/* fixed k iterations */

.Linner:
	/* mid = lo + ((hi - lo) >> 1); logical shift avoids signed overflow */
	vpsubq  %ymm1, %ymm2, %ymm3
	vpsrlq  $1, %ymm3, %ymm3
	vpaddq  %ymm1, %ymm3, %ymm3
	/* clamp mid into [0, n-1] so the gather index is always in bounds */
	vpcmpgtq %ymm9, %ymm3, %ymm5	/* c = (mid > n-1) */
	vpxor   %ymm5, %ymm11, %ymm6	/* ~c */
	vpand   %ymm6, %ymm3, %ymm6	/* mid & ~c */
	vpand   %ymm5, %ymm9, %ymm12	/* (n-1) & c */
	vpor    %ymm12, %ymm6, %ymm3	/* clamped mid */
	/* vals = sorted[mid] */
	vpgatherqq (%rsi,%ymm3,8), %ymm4, %ymm11
	/* m = (key > sorted[mid]); ties move hi down => first position >= key */
	vpcmpgtq %ymm4, %ymm0, %ymm7
	vpand   %ymm5, %ymm7, %ymm12	/* mc = c & m: only lanes stuck at hi=n */
	vpaddq  %ymm10, %ymm3, %ymm5	/* midp1 = clamped mid + 1 */
	/* lo = m ? midp1 : lo */
	vpandn  %ymm1, %ymm7, %ymm6
	vpand   %ymm7, %ymm5, %ymm5
	vpor    %ymm5, %ymm6, %ymm1
	/* hi = m ? (clamped mid) : hi, then +1 exactly where mc (there the
	   true, unclamped mid is n, restoring hi = lo = n) */
	vpandn  %ymm2, %ymm7, %ymm6
	vpand   %ymm7, %ymm3, %ymm3
	vpor    %ymm3, %ymm6, %ymm2
	vpaddq  %ymm12, %ymm2, %ymm2
	dec  %r10
	jne  .Linner

	testl %r11d, %r11d
	jne  .Ltstore
	vmovdqu %ymm1, (%r12)
	jmp  .Lnext
.Ltstore:
	vpmaskmovq %ymm1, %ymm13, (%r12) /* only active lanes written */
.Lnext:
	test %r13, %r13
	jne  .Louter

	vzeroupper
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbx
	ret
	.size lower_bound, .-lower_bound
