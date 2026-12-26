/* fwd_bwd_apply.S
 *
 *   void fwd_bwd_apply(const double *w, double *g, const double *M,
 *                      long cols, double *h, const double *z, long rows);
 *
 *   M is rows x cols, column-major:  M(i,j) == M[j*rows + i]
 *   Computes   g = M * w        (g has rows entries)
 *              h = M^T * z      (h has cols entries)
 *
 *   System V AMD64 args:
 *      rdi = w, rsi = g, rdx = M, rcx = cols,
 *      r8  = h, r9  = z,  stack arg (8(%rsp) at entry) = rows
 *
 *   GNU as, AT&T syntax, x86-64 Linux.  Uses AVX only (no AVX-512, no FMA).
 *
 *   Strategy: walk the columns of M once.  For column j (pointer p = M + j*rows)
 *      g[i] += p[i] * w[j]   for all i
 *      h[j]  = sum_i p[i] * z[i]
 *   g is cleared first so that the column accumulation is well defined.
 *   Inner loop: 3/4/8 elements are handled at a time (scalar head for rows%4,
 *   then 8-wide AVX body, then a possible leftover 4-wide body).
 */

	.text
	.p2align 4
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	/* callee-saved registers we use */
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	32(%rsp), %r12		/* r12 = rows                       */
	movq	%rcx, %r14		/* r14 = cols                       */
	movq	%r12, %r13
	andq	$3, %r13		/* r13 = rows & 3  (scalar head)    */

	/* ---------------- g = 0 ---------------- */
	vxorpd	%ymm7, %ymm7, %ymm7
	movq	%rsi, %rax		/* g cursor                         */
	movq	%r12, %r11		/* elements left                    */
.Lzero4:
	cmpq	$4, %r11
	jb	.Lzero_tail
	vmovupd	%ymm7, (%rax)
	addq	$32, %rax
	subq	$4, %r11
	jmp	.Lzero4
.Lzero_tail:
	testq	%r11, %r11
	jz	.Lzero_done
.Lzero1:
	vmovsd	%xmm7, (%rax)
	addq	$8, %rax
	decq	%r11
	jnz	.Lzero1
.Lzero_done:

	testq	%r14, %r14
	jz	.Ldone

	/* ------------- main loop over columns ------------- */
	/* rdi = &w[j], rdx = &M[j*rows], r8 = &h[j]          */
.Lcol:
	vbroadcastsd	(%rdi), %ymm0		/* ymm0 = w[j] in all lanes  */
	vxorpd	%ymm3, %ymm3, %ymm3		/* dot accumulator 0         */
	vxorpd	%ymm8, %ymm8, %ymm8		/* dot accumulator 1         */
	vxorpd	%xmm4, %xmm4, %xmm4		/* dot accumulator (head)    */

	/* --- scalar head: elements [0, rows&3) --- */
	movq	%r13, %r11			/* count                     */
	movq	%rsi, %rax			/* g cursor                  */
	movq	%rdx, %rcx			/* M cursor                  */
	movq	%r9, %r10			/* z cursor                  */
	testq	%r11, %r11
	jz	.Lvec_setup
.Lhead:
	vmovsd	(%rcx), %xmm5			/* t = M(i,j)                */
	vmulsd	%xmm0, %xmm5, %xmm6		/* t * w[j]                  */
	vmovsd	(%rax), %xmm7			/* g[i]                      */
	vaddsd	%xmm7, %xmm6, %xmm7
	vmovsd	%xmm7, (%rax)			/* g[i] += M(i,j)*w[j]       */
	vmulsd	(%r10), %xmm5, %xmm5		/* t * z[i]                  */
	vaddsd	%xmm5, %xmm4, %xmm4
	addq	$8, %rax
	addq	$8, %rcx
	addq	$8, %r10
	decq	%r11
	jnz	.Lhead

.Lvec_setup:
	movq	%r12, %r11
	subq	%r13, %r11			/* count, multiple of 4      */
	leaq	(%rsi,%r13,8), %rax		/* g cursor                  */
	leaq	(%rdx,%r13,8), %rcx		/* M cursor                  */
	leaq	(%r9,%r13,8), %r10		/* z cursor                  */

	cmpq	$8, %r11
	jb	.Lvec4_test

	/* --- 8 wide vector body --- */
.Lvec8:
	vmovupd	(%rcx), %ymm1			/* m0 = M[i..i+3]            */
	vmovupd	32(%rcx), %ymm2			/* m1 = M[i+4..i+7]          */
	vmovupd	(%rax), %ymm5			/* g0                        */
	vmovupd	32(%rax), %ymm6			/* g1                        */
	vmulpd	%ymm0, %ymm1, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	vmovupd	%ymm5, (%rax)			/* g0 += m0*w                */
	vmulpd	%ymm0, %ymm2, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rax)			/* g1 += m1*w                */
	vmovupd	(%r10), %ymm5			/* z0                        */
	vmovupd	32(%r10), %ymm6			/* z1                        */
	vmulpd	%ymm5, %ymm1, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3		/* acc0 += m0*z0             */
	vmulpd	%ymm6, %ymm2, %ymm7
	vaddpd	%ymm7, %ymm8, %ymm8		/* acc1 += m1*z1             */
	addq	$64, %rax
	addq	$64, %rcx
	addq	$64, %r10
	subq	$8, %r11
	cmpq	$8, %r11
	jae	.Lvec8

.Lvec4_test:
	testq	%r11, %r11
	jz	.Ldot

	/* --- 4 wide vector body (exactly one run) --- */
.Lvec4:
	vmovupd	(%rcx), %ymm1
	vmovupd	(%rax), %ymm2
	vmovupd	(%r10), %ymm6
	vmulpd	%ymm0, %ymm1, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)			/* g += m*w                  */
	vmulpd	%ymm6, %ymm1, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3		/* acc0 += m*z               */

	/* --- horizontal reduction and store h[j] --- */
.Ldot:
	vaddpd	%ymm8, %ymm3, %ymm3		/* combine accumulators      */
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3		/* add scalar head partial   */
	vmovsd	%xmm3, (%r8)			/* h[j]                      */

	/* --- next column --- */
	addq	$8, %rdi			/* w[j+1]                    */
	addq	$8, %r8				/* h[j+1]                    */
	leaq	(%rdx,%r12,8), %rdx		/* M pointer -> next column  */
	decq	%r14
	jnz	.Lcol

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	fwd_bwd_apply, .-fwd_bwd_apply

	.section	.note.GNU-stack,"",@progbits
