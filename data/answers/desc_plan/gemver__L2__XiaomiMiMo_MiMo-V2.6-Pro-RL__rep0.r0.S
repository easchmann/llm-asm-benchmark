/*
 * gemver.S -- x86-64 (System V, GNU as, AT&T) implementation of
 *
 *   A = A + u1 v1^T + u2 v2^T
 *   x = x + beta * A^T y + z
 *   w = w + alpha * A x
 *
 * A is n x n, row major.  Nothing but SSE2 / AVX is used (no FMA,
 * no AVX-512), no calls are made, and no read/write ever goes past
 * element n-1 of any vector.
 */

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	/* ---------------- prologue / argument set-up ---------------- */
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp			/* locals: rbp-48..rbp-72 */

	movq	%rdi, %rbx			/* n                             */
	movq	%rsi, %r12			/* A                             */
	movq	24(%rbp), %r13			/* x                             */
	movq	16(%rbp), %r14			/* w                             */
	movq	%rbx, %r15
	salq	$3, %r15			/* 8*n : row stride of A, bytes  */
	vmovsd	%xmm0, -48(%rbp)		/* alpha                         */
	vmovsd	%xmm1, -56(%rbp)		/* beta                          */

	/* =============== phase 1: A += u1 v1^T + u2 v2^T =============== */
	movq	%rcx, %r10			/* v1 base                       */
	movq	%r9,  %r11			/* v2 base                       */
	movq	%r12, %rsi			/* A row pointer                 */
	movq	%rbx, %rax			/* rows left                     */
	/* %rdx = u1 ptr, %r8 = u2 ptr (leave argument registers as is)  */

	.p2align 4
.Lp1_row:
	vmovsd	(%rdx), %xmm5			/* u1[i]                         */
	vmovsd	(%r8), %xmm6			/* u2[i]                         */
	vmovsd	%xmm5, -64(%rbp)
	vbroadcastsd	-64(%rbp), %ymm3	/* [u1i u1i u1i u1i]             */
	vmovsd	%xmm6, -64(%rbp)
	vbroadcastsd	-64(%rbp), %ymm4	/* [u2i u2i u2i u2i]             */
	/* xmm3 / xmm4 hold [u1i,u1i] / [u2i,u2i] for the 2-wide tail     */

	xorq	%rcx, %rcx
	movq	%rbx, %rdi
	shrq	$2, %rdi
	je	.Lp1_tail

	.p2align 4
.Lp1_vec:
	vmovupd	(%rsi,%rcx), %ymm0		/* A row chunk                   */
	vmovupd	(%r10,%rcx), %ymm1		/* v1 chunk                      */
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%r11,%rcx), %ymm2		/* v2 chunk                      */
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rcx)
	addq	$32, %rcx
	decq	%rdi
	jnz	.Lp1_vec

.Lp1_tail:
	testb	$2, %bl
	jz	.Lp1_t1
	vmovupd	(%rsi,%rcx), %xmm0
	vmovupd	(%r10,%rcx), %xmm1
	vmulpd	%xmm3, %xmm1, %xmm1
	vmovupd	(%r11,%rcx), %xmm2
	vmulpd	%xmm4, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%rsi,%rcx)
	addq	$16, %rcx
.Lp1_t1:
	testb	$1, %bl
	jz	.Lp1_next
	vmovsd	(%rsi,%rcx), %xmm0
	vmovsd	(%r10,%rcx), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vmovsd	(%r11,%rcx), %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rcx)
.Lp1_next:
	addq	%r15, %rsi			/* next A row                    */
	addq	$8, %rdx			/* next u1[i]                    */
	addq	$8, %r8				/* next u2[i]                    */
	decq	%rax
	jnz	.Lp1_row

	/* ============ phase 2: x += beta * A^T y + z ===================
	 * rewritten as   for i: t = beta*y[i];  for j: x[j] += t*A[i][j]
	 * then x[j] += z[j]  -- all accesses on A are along a row.
	 */
	vmovsd	-56(%rbp), %xmm7		/* beta                          */
	movq	32(%rbp), %r10			/* y pointer (moving)            */
	movq	%rsi, %rsi
	movq	%r12, %rsi			/* restart at the first A row    */
	movq	%rbx, %rax			/* rows left                     */

	.p2align 4
.Lp2_row:
	vmovsd	(%r10), %xmm5			/* y[i]                          */
	vmulsd	%xmm7, %xmm5, %xmm5		/* t = beta*y[i]                 */
	vmovsd	%xmm5, -64(%rbp)
	vbroadcastsd	-64(%rbp), %ymm3	/* [t t t t]                     */

	xorq	%rcx, %rcx
	movq	%rbx, %rdi
	shrq	$2, %rdi
	je	.Lp2_tail

	.p2align 4
.Lp2_vec:
	vmovupd	(%rsi,%rcx), %ymm0		/* A row chunk                   */
	vmovupd	(%r13,%rcx), %ymm1		/* x chunk                       */
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rcx)
	addq	$32, %rcx
	decq	%rdi
	jnz	.Lp2_vec

.Lp2_tail:
	testb	$2, %bl
	jz	.Lp2_t1
	vmovupd	(%rsi,%rcx), %xmm0
	vmovupd	(%r13,%rcx), %xmm1
	vmulpd	%xmm3, %xmm0, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm1
	vmovupd	%xmm1, (%r13,%rcx)
	addq	$16, %rcx
.Lp2_t1:
	testb	$1, %bl
	jz	.Lp2_next
	vmovsd	(%rsi,%rcx), %xmm0
	vmovsd	(%r13,%rcx), %xmm1
	vmulsd	%xmm5, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rcx)
.Lp2_next:
	addq	%r15, %rsi
	addq	$8, %r10			/* next y[i]                     */
	decq	%rax
	jnz	.Lp2_row

	/* x[j] += z[j]  (done exactly once) */
	movq	40(%rbp), %r11			/* z base                        */
	xorq	%rcx, %rcx
	movq	%rbx, %rdi
	shrq	$2, %rdi
	je	.Lz_tail
	.p2align 4
.Lz_vec:
	vmovupd	(%r13,%rcx), %ymm0
	vmovupd	(%r11,%rcx), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rcx)
	addq	$32, %rcx
	decq	%rdi
	jnz	.Lz_vec
.Lz_tail:
	testb	$2, %bl
	jz	.Lz_t1
	vmovupd	(%r13,%rcx), %xmm0
	vmovupd	(%r11,%rcx), %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%r13,%rcx)
	addq	$16, %rcx
.Lz_t1:
	testb	$1, %bl
	jz	.Lp2_done
	vmovsd	(%r13,%rcx), %xmm0
	vaddsd	(%r11,%rcx), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rcx)
.Lp2_done:

	/* ================= phase 3: w += alpha * A x ================== */
	movq	%r12, %rsi			/* A row pointer                 */
	movq	%r14, %rdx			/* w pointer (moving)            */
	movq	%rbx, %rax			/* rows left                     */

	.p2align 4
.Lp3_row:
	vxorpd	%xmm4, %xmm4, %xmm4		/* accumulator 0                 */
	vxorpd	%xmm5, %xmm5, %xmm5		/* accumulator 1                 */
	vxorpd	%xmm6, %xmm6, %xmm6		/* accumulator 2                 */
	vxorpd	%xmm7, %xmm7, %xmm7		/* accumulator 3                 */
	vxorpd	%xmm8, %xmm8, %xmm8		/* scalar tail accumulator       */

	xorq	%rcx, %rcx
	movq	%rbx, %rdi
	shrq	$4, %rdi			/* 16-element blocks             */
	je	.Lp3_fours

	.p2align 4
.Lp3_vec16:
	vmovupd	(%rsi,%rcx), %ymm0
	vmovupd	(%r13,%rcx), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	32(%rsi,%rcx), %ymm2
	vmovupd	32(%r13,%rcx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	64(%rsi,%rcx), %ymm0
	vmovupd	64(%r13,%rcx), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm6, %ymm6
	vmovupd	96(%rsi,%rcx), %ymm2
	vmovupd	96(%r13,%rcx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm7, %ymm7
	addq	$128, %rcx
	decq	%rdi
	jnz	.Lp3_vec16

.Lp3_fours:
	movq	%rbx, %rdi
	shrq	$2, %rdi
	andq	$3, %rdi			/* remaining 4-element blocks    */
	je	.Lp3_tail
	.p2align 4
.Lp3_vec4:
	vmovupd	(%rsi,%rcx), %ymm0
	vmovupd	(%r13,%rcx), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	$32, %rcx
	decq	%rdi
	jnz	.Lp3_vec4

.Lp3_tail:
	testb	$2, %bl
	jz	.Lp3_t1
	vmovupd	(%rsi,%rcx), %xmm0
	vmovupd	(%r13,%rcx), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm8, %xmm8
	addq	$16, %rcx
.Lp3_t1:
	testb	$1, %bl
	jz	.Lp3_red
	vmovsd	(%rsi,%rcx), %xmm0
	vmovsd	(%r13,%rcx), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm8, %xmm8

.Lp3_red:
	vaddpd	%ymm5, %ymm4, %ymm0
	vaddpd	%ymm7, %ymm6, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0		/* full 4-lane sum in one lane   */
	vaddsd	%xmm8, %xmm0, %xmm8
	vmulsd	-48(%rbp), %xmm8, %xmm8		/* * alpha                       */
	vaddsd	(%rdx), %xmm8, %xmm8		/* + w[i]                        */
	vmovsd	%xmm8, (%rdx)
	addq	$8, %rdx
	addq	%r15, %rsi
	decq	%rax
	jnz	.Lp3_row

	/* ---------------- epilogue ---------------- */
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
