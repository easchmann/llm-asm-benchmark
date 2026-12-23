/* lower_bound: for each key, index of first element >= key (i.e. std::lower_bound)
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Algorithm: binary lifting with steps P, P/2, ..., 1 where
 * P = 2^floor(log2(n)).  AVX2 path processes 4 keys per block using
 * VPGATHERQQ; the last q % 4 keys are handled by a scalar loop.
 */
	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbp
	pushq	%rbx

	/* P = greatest power of two <= n  (bsr valid: n >= 1) */
	bsrq	%rdi, %rax		/* rax = floor(log2(n)) */
	movq	%rcx, %r11		/* save keys ptr while cl is borrowed */
	movq	%rax, %rcx		/* cl = shift count */
	movl	$1, %r10d
	shlq	%r10			/* r10 = P */
	movq	%r11, %rcx		/* restore keys ptr */

	leaq	-4(%rdx), %r11		/* r11 = q - 4: signed vector-loop bound */
	xorl	%r9d, %r9d		/* r9 = t = 0 */

	/* AVX2 constants */
	vmovq	%rdi, %xmm15
	vpbroadcastq %xmm15, %ymm9	/* ymm9 = n x4 */
	movl	$1, %eax
	vmovq	%rax, %xmm15
	vpbroadcastq %xmm15, %ymm10	/* ymm10 = 1 x4 */
	vmovq	%r10, %xmm15
	vpbroadcastq %xmm15, %ymm11	/* ymm11 = P x4 */
	vpcmpeqd %ymm12, %ymm12, %ymm12	/* ymm12 = all ones */

	/* -------- vector loop: 4 keys per iteration -------- */
.Lvector_loop:
	cmpq	%r11, %r9
	jg	.Lscalar_tail		/* exit when t > q - 4 */

	vmovdqu	(%rcx,%r9,8), %ymm0	/* ymm0 = 4 keys */
	vpxor	%ymm1, %ymm1, %ymm1	/* ymm1 = pos = 0 */
	vmovdqa	%ymm11, %ymm2		/* ymm2 = step = P */
	movq	%r10, %rax		/* scalar step loop control */

.Lstep_loop:
	vpaddq	%ymm2, %ymm1, %ymm3	/* ymm3 = candidate = pos + step */
	vpcmpgtq %ymm9, %ymm3, %ymm4	/* ymm4 = (candidate > n) */
	vpxor	%ymm12, %ymm4, %ymm5	/* ymm5 = in-range mask (candidate <= n) */
	vpsubq	%ymm10, %ymm3, %ymm6	/* ymm6 = candidate - 1 */
	vmovdqa	%ymm0, %ymm7		/* out-of-range lanes keep the key */
	vpgatherqq %ymm5, (%rsi,%ymm6,8), %ymm7
	vpcmpgtq %ymm7, %ymm0, %ymm8	/* ymm8 = (key > val) <=> val < key */
	vpblendvb %ymm8, %ymm3, %ymm1, %ymm1 /* pos = pred ? candidate : pos */
	vpsrlq	$1, %ymm2, %ymm2	/* step >>= 1 */
	shrq	$1, %rax
	jnz	.Lstep_loop

	vmovdqu	%ymm1, (%r8,%r9,8)	/* store 4 results */
	addq	$4, %r9
	jmp	.Lvector_loop

	/* -------- scalar tail: remaining q % 4 keys -------- */
.Lscalar_tail:
	cmpq	%rdx, %r9
	jge	.Ldone			/* exit when t >= q */

	movq	(%rcx,%r9,8), %rbp	/* rbp = key */
	xorl	%eax, %eax		/* rax = pos = 0 */
	movq	%r10, %rbx		/* rbx = step = P */

.Ltail_step:
	leaq	(%rax,%rbx), %r11	/* r11 = candidate = pos + step */
	cmpq	%rdi, %r11
	jg	.Ltail_next		/* skip access if candidate > n */
	cmpq	%rbp, -8(%rsi,%r11,8)	/* sorted[candidate-1] vs key */
	cmovlq	%r11, %rax		/* if val < key: pos = candidate */
.Ltail_next:
	shrq	$1, %rbx
	jnz	.Ltail_step

	movq	%rax, (%r8,%r9,8)
	incq	%r9
	jmp	.Lscalar_tail

.Ldone:
	vzeroupper
	popq	%rbx
	popq	%rbp
	ret
	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
