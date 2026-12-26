/*  prefix_sum.S
 *
 *  void prefix_sum(long n, const long *a, long *out);
 *
 *  Inclusive prefix sum over 64-bit signed integers:
 *      out[i] = sum_{j=0..i} a[j],   0 <= i < n     (n >= 1)
 *
 *  System V AMD64:   n -> rdi,  a -> rsi,  out -> rdx
 *
 *  AVX2 main loop (4 elements per block):
 *
 *     v = [a0, a1, a2, a3]                              (vmovdqu)
 *     s = v + (v shifted left 8 bytes within each 128-bit lane)
 *       = [a0, a0+a1, a2, a2+a3]                        (vpslldq + vpaddq)
 *     x = s[1] = a0+a1, broadcast with vpermq ($0x55)
 *     p = s + [0, 0, x, x]                              (vperm2i128 $0x08)
 *       = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]            (local inclusive scan)
 *     out = p + [C, C, C, C]        (ymm4 holds the carry C broadcast)
 *     C += p[3]                     (p[3] == block total)
 *
 *  The loop-carried dependency is therefore a single vpaddq (1 cycle),
 *  all memory accesses are unaligned, the remaining 0..3 elements are
 *  handled by a small scalar tail loop holding the running sum in %r8.
 */

	.file	"prefix_sum.S"
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	xorl	%eax, %eax			/* i = 0 (element index)          */
	vpxor	%ymm4, %ymm4, %ymm4		/* ymm4 = [C,C,C,C], C = 0       */

	movq	%rdi, %rcx
	shrq	$2, %rcx			/* rcx = n / 4 (full blocks)     */
	cmpq	$2, %rcx
	jb	.Lrest				/* fewer than 2 blocks -> slow path */

	.p2align 5,,31
.Ltwo:
	/* ---------- block A : elements i .. i+3 -------------------------- */
	vmovdqu	(%rsi,%rax,8), %ymm0		/* v = a[i..i+3]                */
	vpslldq	$8, %ymm0, %ymm1		/* [0, a0, 0, a2]               */
	vpaddq	%ymm1, %ymm0, %ymm1		/* [a0, a0+a1, a2, a2+a3]       */
	vpermq	$0x55, %ymm1, %ymm2		/* x = a0+a1, broadcast         */
	vperm2i128	$0x08, %ymm2, %ymm2, %ymm2	/* [0, 0, x, x]          */
	vpaddq	%ymm2, %ymm1, %ymm1		/* p = local inclusive prefix   */
	vpaddq	%ymm1, %ymm4, %ymm3		/* out = p + C                  */
	vmovdqu	%ymm3, (%rdx,%rax,8)		/* store out[i..i+3]            */
	vpermq	$0xFF, %ymm1, %ymm2		/* broadcast p[3] = block total */
	vpaddq	%ymm2, %ymm4, %ymm4		/* C += block total             */

	/* ---------- block B : elements i+4 .. i+7 ------------------------ */
	vmovdqu	32(%rsi,%rax,8), %ymm0
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm1
	vpermq	$0x55, %ymm1, %ymm2
	vperm2i128	$0x08, %ymm2, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm4, %ymm3
	vmovdqu	%ymm3, 32(%rdx,%rax,8)
	vpermq	$0xFF, %ymm1, %ymm2
	vpaddq	%ymm2, %ymm4, %ymm4

	addq	$8, %rax			/* i += 8                       */
	subq	$2, %rcx
	cmpq	$2, %rcx
	jae	.Ltwo

.Lrest:
	testq	%rcx, %rcx			/* still one full block left?   */
	jz	.Ltail

	/* ---------- single remaining block : elements i .. i+3 ---------- */
	vmovdqu	(%rsi,%rax,8), %ymm0
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm1
	vpermq	$0x55, %ymm1, %ymm2
	vperm2i128	$0x08, %ymm2, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm4, %ymm3
	vmovdqu	%ymm3, (%rdx,%rax,8)
	vpermq	$0xFF, %ymm1, %ymm2
	vpaddq	%ymm2, %ymm4, %ymm4
	addq	$4, %rax

	/* ---------- scalar tail : 0 .. 3 elements ----------------------- */
.Ltail:
	cmpq	%rdi, %rax
	jge	.Ldone
	vmovq	%xmm4, %r8			/* running sum so far (0 if none) */

	.p2align 4
.Ltail_loop:
	addq	(%rsi,%rax,8), %r8		/* sum += a[i]                  */
	movq	%r8, (%rdx,%rax,8)		/* out[i] = sum                 */
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
