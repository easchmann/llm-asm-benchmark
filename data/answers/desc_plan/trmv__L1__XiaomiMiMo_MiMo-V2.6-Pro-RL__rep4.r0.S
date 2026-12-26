/* trmv.S — y[i] = sum_{j=0..i} L[i][j] * x[j],  L stored row-major (lower triangle used)
 *
 * SysV x86-64:  n=%rdi, L=%rsi, x=%rdx, y=%rcx
 * Uses only AVX (256-bit and 128-bit packed double) + scalar SSE2 doubles.
 * No callee-saved registers, no stack, no calls.
 */
	.file	"trmv.S"
	.text
	.p2align 4
	.globl	trmv
	.type	trmv, @function
trmv:
	/* %rdi = n (constant), %rsi = pRow (&L[i][0]), %rdx = x base,
	   %rcx = pY (&y[i]), %r8 = m = i+1, %r9 = rowsLeft,
	   %r10 = pL, %r11 = pX, %rax = pairs counter                        */
	testq	%rdi, %rdi
	jle	.Lret			/* defensive: n <= 0 -> nothing to do */

	movq	$1, %r8			/* m = 1 (row 0 has one term) */
	movq	%rdi, %r9		/* rowsLeft = n */

	.p2align 4
.Lrow:
	movq	%rsi, %r10		/* pL = &L[i][0] */
	movq	%rdx, %r11		/* pX = &x[0]    */
	movq	%r8, %rax
	shrq	$3, %rax		/* pairs = m >> 3  (8 terms per iteration) */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	testq	%rax, %rax
	jz	.La_done

	.p2align 4
.La_loop:
	vmovupd	(%r10), %ymm2
	vmovupd	(%r11), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%r10), %ymm4
	vmovupd	32(%r11), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	addq	$64, %r10
	addq	$64, %r11
	decq	%rax
	jnz	.La_loop
.La_done:
	/* Phase B: 4 more terms iff bit2(m) == 1 */
	testb	$4, %r8b
	jz	.Lb_done
	vmovupd	(%r10), %ymm2
	vmovupd	(%r11), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r10
	addq	$32, %r11
.Lb_done:
	/* reduce the two 256-bit accumulators to one scalar in %xmm0
	   (adds 0.0 on rows with fewer than 8 terms) */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm6
	vaddpd	%xmm6, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm7
	vaddsd	%xmm7, %xmm0, %xmm0

	/* Phase C: 2 more terms iff bit1(m) == 1 */
	testb	$2, %r8b
	jz	.Lc_done
	vmovupd	(%r10), %xmm2
	vmovupd	(%r11), %xmm3
	vmulpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$16, %r10
	addq	$16, %r11
.Lc_done:
	/* Phase D: 1 more term iff bit0(m) == 1 */
	testb	$1, %r8b
	jz	.Ld_done
	vmovsd	(%r10), %xmm2
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
.Ld_done:
	vmovsd	%xmm0, (%rcx)		/* y[i] = sum */

	addq	$8, %rcx		/* pY  += 8   */
	leaq	(%rsi,%rdi,8), %rsi	/* pRow += 8*n */
	incq	%r8			/* m    += 1   */
	decq	%r9			/* rowsLeft--  */
	jnz	.Lrow

.Lret:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
