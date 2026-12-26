	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rdi, %r14			/* r14 = n */
	movq	%rsi, %rbx			/* rbx = sorted */
	movq	%rdx, %r15			/* r15 = q */
	movq	%rcx, %r12			/* r12 = keys */
	movq	%r8,  %r13			/* r13 = idx */
	xorl	%r9d, %r9d			/* r9 = j = 0 */
	vpcmpeqd %ymm7, %ymm7, %ymm7		/* ymm7 = all ones (mid - ymm7 = mid+1) */

	/* -------- vector loop: 4 keys per iteration -------- */
.Lvec_loop:
	movq	%r15, %rax
	subq	%r9, %rax			/* keys remaining */
	cmpq	$4, %rax
	jl	.Ltail

	vmovdqu	(%r12,%r9,8), %ymm0		/* ymm0 = keys[j..j+3] */
	vpxor	%ymm1, %ymm1, %ymm1		/* ymm1 = lo = 0 */
	vmovq	%r14, %xmm2
	vpbroadcastq %xmm2, %ymm2		/* ymm2 = hi = n */

.Lsearch4:
	vpcmpgtq %ymm1, %ymm2, %ymm5		/* ymm5 = active = (hi > lo) */
	vmovmskpd %ymm5, %eax
	testl	%eax, %eax
	jz	.Lstore4			/* all lanes converged */

	vpsubq	%ymm1, %ymm2, %ymm3		/* hi - lo */
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3		/* ymm3 = mid = lo + ((hi-lo)>>1) */

	vmovdqa	%ymm5, %ymm8			/* fresh mask (gather zeroes it) */
	vpgatherqq %ymm8, (%rbx,%ymm3,8), %ymm4	/* ymm4 = sorted[mid], active lanes */

	vpcmpgtq %ymm4, %ymm0, %ymm6		/* key > sorted[mid] <=> sorted[mid] < key */
	vpand	%ymm5, %ymm6, %ymm6		/* take &= active */

	vpsubq	%ymm7, %ymm3, %ymm9		/* ymm9 = mid + 1 */

	vpblendvb %ymm6, %ymm9, %ymm1, %ymm1	/* lo = take ? mid+1 : lo */
	vpblendvb %ymm6, %ymm3, %ymm2, %ymm2	/* hi = take ? hi    : mid */
	jmp	.Lsearch4

.Lstore4:
	vmovdqu	%ymm1, (%r13,%r9,8)		/* idx[j..j+3] = lo */
	addq	$4, %r9
	jmp	.Lvec_loop

	/* -------- scalar tail: q % 4 keys (or all keys if q < 4) -------- */
.Ltail:
	cmpq	%r15, %r9
	jge	.Ldone

	movq	(%r12,%r9,8), %r10		/* r10 = key */
	xorl	%r11d, %r11d			/* r11 = lo = 0 */
	movq	%r14, %rax			/* rax = hi = n */

.Lsearch1:
	movq	%rax, %rcx
	subq	%r11, %rcx
	shrq	$1, %rcx
	addq	%r11, %rcx			/* rcx = mid = lo + ((hi-lo)>>1) */
	leaq	1(%rcx), %rdx			/* rdx = mid+1 (flags untouched) */
	cmpq	(%rbx,%rcx,8), %r10		/* compare key vs sorted[mid] */
	cmovg	%rdx, %r11			/* sorted[mid] <  key -> lo = mid+1 */
	cmovle	%rcx, %rax			/* sorted[mid] >= key -> hi = mid  */
	cmpq	%rax, %r11
	jl	.Lsearch1			/* while lo < hi */

	movq	%r11, (%r13,%r9,8)		/* idx[j] = lo */
	incq	%r9
	jmp	.Ltail

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
