/* bicg.S -- fused BiCG kernel for x86-64 (System V ABI), AVX/AVX2
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix, row-major: element (i, j) is A[i*m + j].
 * s = A^T * r   (s and p have m elements)
 * q = A   * p   (q and r have n elements)
 *
 * Strategy: one fused pass over the matrix, processing 8 columns at a time.
 * For a column block the accumulator vector for s stays in registers while
 * the rows are streamed through, and the partial dot products are added to q.
 * Only (m & 7) leftover columns are handled with scalar code.
 * Only AVX (no AVX-512, no FMA) instructions are used; all loads/stores are
 * unaligned, so no alignment assumptions are made about the arrays.
 */

	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r */
	movq	8(%rsp), %rax		/* r */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* rbx = m  (row stride in elements) */
	movq	%rsi, %r11		/* r11 = n */
	movq	%rdx, %r15		/* r15 = A */
	movq	%rcx, %r12		/* r12 = s */
	movq	%r8,  %rbp		/* rbp = q */
	movq	%r9,  %r13		/* r13 = p */
	movq	%rax, %r14		/* r14 = r */

	/* ---------------- zero s[0 .. m-1] ---------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r12, %rdi
	movq	%rbx, %rax		/* count = m */
	movq	%rax, %rcx
	andq	$-4, %rcx
	je	.Lzs_tail
.Lzs_loop:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	jnz	.Lzs_loop
.Lzs_tail:
	andq	$3, %rax
	je	.Lzq
.Lzs_s:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	subq	$1, %rax
	jnz	.Lzs_s

	/* ---------------- zero q[0 .. n-1] ---------------- */
.Lzq:
	movq	%rbp, %rdi
	movq	%r11, %rax		/* count = n */
	movq	%rax, %rcx
	andq	$-4, %rcx
	je	.Lzq_tail
.Lzq_loop:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	jnz	.Lzq_loop
.Lzq_tail:
	andq	$3, %rax
	je	.Ltail_begin
.Lzq_s:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	subq	$1, %rax
	jnz	.Lzq_s

	/* ---------- leftover columns (m & 7), scalar ---------- */
.Ltail_begin:
	movq	%rbx, %rax
	andq	$7, %rax		/* t = m & 7 */
	je	.Lblk_begin
	movq	%r15, %rdi		/* A row base */
	movq	%r14, %r8		/* r pointer */
	movq	%rbp, %r9		/* q pointer */
	movq	%r11, %r10		/* row counter */
.Ltail_row:
	vmovsd	(%r8), %xmm0		/* xmm0 = r_i */
	vxorpd	%xmm2, %xmm2, %xmm2	/* dot accumulator */
	movq	%rdi, %rsi		/* A  column pointer */
	movq	%r12, %rcx		/* s  column pointer */
	movq	%r13, %rdx		/* p  column pointer */
	movq	%rbx, %rax
	andq	$7, %rax		/* k counter = t */
.Ltail_k:
	vmovsd	(%rsi), %xmm1		/* a = A[i][k] */
	vmulsd	%xmm0, %xmm1, %xmm3	/* a * r_i */
	vaddsd	(%rcx), %xmm3, %xmm3	/* + s[k] */
	vmovsd	%xmm3, (%rcx)		/* s[k] */
	vmulsd	(%rdx), %xmm1, %xmm3	/* a * p[k] */
	vaddsd	%xmm2, %xmm3, %xmm2	/* dot += */
	addq	$8, %rsi
	addq	$8, %rcx
	addq	$8, %rdx
	subq	$1, %rax
	jnz	.Ltail_k
	vaddsd	(%r9), %xmm2, %xmm2	/* q[i] += dot */
	vmovsd	%xmm2, (%r9)
	leaq	(%rdi, %rbx, 8), %rdi	/* next row of A */
	addq	$8, %r8
	addq	$8, %r9
	subq	$1, %r10
	jnz	.Ltail_row

	/* ------- main blocks: 8 columns of A per iteration ------- */
.Lblk_begin:
	movq	%rbx, %rcx
	andq	$7, %rcx		/* t = m & 7 */
	leaq	(%r15, %rcx, 8), %r15	/* A -> first full column */
	leaq	(%r12, %rcx, 8), %rsi	/* s -> first full column */
	leaq	(%r13, %rcx, 8), %rdx	/* p -> first full column */
	movq	%rbx, %rdi
	shrq	$3, %rdi		/* number of 8-column blocks */
	je	.Ldone

.Lblk:
	vmovupd	(%rdx), %ymm12		/* p block, lanes 0..3 */
	vmovupd	32(%rdx), %ymm13	/* p block, lanes 4..7 */
	vxorpd	%ymm14, %ymm14, %ymm14	/* s accumulators */
	vxorpd	%ymm15, %ymm15, %ymm15
	movq	%r15, %rax		/* A pointer for this block */
	movq	%r14, %r8		/* r pointer */
	movq	%rbp, %r9		/* q pointer */
	movq	%r11, %rcx		/* row counter */
.Lrow:
	vbroadcastsd	(%r8), %ymm0		/* r_i */
	vmovupd	(%rax), %ymm1			/* A[i][jb .. jb+3] */
	vmovupd	32(%rax), %ymm2			/* A[i][jb+4 .. jb+7] */

	/* s_acc += A_row * r_i */
	vmulpd	%ymm0, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm14, %ymm14
	vmulpd	%ymm0, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm15, %ymm15

	/* partial dot product of this column block with p */
	vmulpd	%ymm12, %ymm1, %ymm3
	vmulpd	%ymm13, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vaddsd	(%r9), %xmm3, %xmm3		/* q[i] += partial */
	vmovsd	%xmm3, (%r9)

	leaq	(%rax, %rbx, 8), %rax		/* next row of A */
	addq	$8, %r8
	addq	$8, %r9
	subq	$1, %rcx
	jnz	.Lrow

	/* commit the s accumulators for this block */
	vmovupd	%ymm14, (%rsi)
	vmovupd	%ymm15, 32(%rsi)
	addq	$64, %rsi
	addq	$64, %rdx
	addq	$64, %r15
	subq	$1, %rdi
	jnz	.Lblk

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
