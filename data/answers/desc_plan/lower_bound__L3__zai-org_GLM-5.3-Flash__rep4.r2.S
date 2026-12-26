/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Vectorized across the keys: 4 keys per ymm, all lanes run the same
 * branchless binary search over `sorted` (values fetched with vpgatherqq).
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

	vmovq %r14, %xmm0
	vpbroadcastq %xmm0, %ymm8	/* ymm8 = broadcast n  (hi init, kept)   */
	lea  -1(%r14), %rax
	vmovq %rax, %xmm0
	vpbroadcastq %xmm0, %ymm9	/* ymm9 = broadcast n-1 (clamp bound)    */
	mov  $1, %rax
	vmovq %rax, %xmm0
	vpbroadcastq %xmm0, %ymm10	/* ymm10 = vector of 1s                  */
	vpcmpeqd %ymm11, %ymm11, %ymm11	/* ymm11 = all-ones constant             */
	vmovdqu .Liota(%rip), %ymm12	/* ymm12 = iota {0,1,2,3}                */

.Louter:
	cmp  $4, %r13
	jb   .Ltail

	/* full block of 4 keys: cursors are NOT advanced here, only after
	   the results are stored, so every store lands inside the array */
	vmovdqu (%rbx), %ymm0
	xorl %r11d, %r11d		/* full-store mode */
	jmp  .Linit

.Ltail:
	/* 1..3 keys left; build active-lane mask: lane i active iff r13 > i */
	vmovq %r13, %xmm0
	vpbroadcastq %xmm0, %ymm7
	vpcmpgtq %ymm12, %ymm7, %ymm13	/* ymm13 = mask, kept until the store */
	vmovdqa %ymm13, %ymm14		/* copy: a masked load destroys its mask reg */
	vpmaskmovq (%rbx), %ymm14, %ymm0
	movl $1, %r11d			/* masked-store mode */

.Linit:
	vpxor  %ymm1, %ymm1, %ymm1	/* lo = 0 */
	vmovdqa %ymm8,  %ymm2		/* hi = n */
	mov  %r15, %r10			/* fixed k iterations */

.Linner:
	/* vpgatherqq clears the mask bits of successfully loaded elements,
	   so the gather mask must be rebuilt every iteration */
	vmovdqa %ymm11, %ymm14
	/* mid = lo + ((hi - lo) >> 1); logical shift avoids signed overflow */
	vpsubq  %ymm1, %ymm2, %ymm3
	vpsrlq  $1, %ymm3, %ymm3
	vpaddq  %ymm1, %ymm3, %ymm3
	/* clamp mid into [0, n-1] so the gather index is always in bounds */
	vpcmpgtq %ymm9, %ymm3, %ymm5	/* c = (mid > n-1) */
	vpandn  %ymm3, %ymm5, %ymm3	/* ~c & mid */
	vpand   %ymm5, %ymm9, %ymm5	/* c & (n-1) */
	vpor    %ymm5, %ymm3, %ymm3	/* clamped mid */
	/* vals = sorted[mid] */
	vpgatherqq %ymm4, (%rsi,%ymm3,8), %ymm14
	/* m = (key > sorted[mid]); ties move hi down => first position >= key */
	vpcmpgtq %ymm4, %ymm0, %ymm7
	vpaddq  %ymm10, %ymm3, %ymm5	/* midp1 = clamped mid + 1 */
	/* lo = m ? midp1 : lo */
	vpandn  %ymm1, %ymm7, %ymm6	/* ~m & lo */
	vpand   %ymm7, %ymm5, %ymm5	/* m & midp1 */
	vpor    %ymm5, %ymm6, %ymm1
	/* hi = m ? hi : mid (blend mid in where NOT m; for a lane already at
	   lo = hi = n, m is true, so hi stays n and lo becomes (n-1)+1 = n) */
	vpandn  %ymm3, %ymm7, %ymm6	/* ~m & mid */
	vpand   %ymm7, %ymm2, %ymm2	/* m & hi */
	vpor    %ymm6, %ymm2, %ymm2
	dec  %r10
	jne  .Linner

	testl %r11d, %r11d
	jne  .Ltstore
	vmovdqu %ymm1, (%r12)
	jmp  .Ladv
.Ltstore:
	vpmaskmovq %ymm1, %ymm13, (%r12) /* only active lanes written */
.Ladv:
	add  $32, %rbx			/* advance cursors only after storing */
	add  $32, %r12
	sub  $4, %r13
	jg   .Louter

	vzeroupper
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbx
	ret
	.size lower_bound, .-lower_bound
