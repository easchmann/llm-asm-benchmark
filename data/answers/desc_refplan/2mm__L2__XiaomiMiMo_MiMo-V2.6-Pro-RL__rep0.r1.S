/*
 * mm2:  D = alpha * A * B * C + beta * D
 *
 *   ni x nk  -> A
 *   nk x nj  -> B
 *   nj x nl  -> C
 *   ni x nl  -> D   (input + output)
 *   ni x nj  -> tmp (scratch, holds alpha*A*B)
 *
 * All matrices are row-major.
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/*
	 * Stack arguments are shifted by the 6 pushes (48 bytes):
	 *   B at 56(%rsp), C at 64(%rsp), D at 72(%rsp).
	 */
	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %r12		/* D (base) */

	vbroadcastsd %xmm1, %ymm3	/* ymm3 = beta (xmm1 keeps beta) */

	movq	%r9, %r14		/* r14 = pointer into A   */
	movq	%r8, %r13		/* r13 = pointer into tmp */
	movq	%rsi, %r9
	andq	$-4, %r9		/* r9 = nj & ~3 : vector limit for width nj */

	/* =========================================================
	 * Phase 1:  tmp = alpha * A * B
	 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
	 *   rbx = i, rbp = k, rax = j
	 *   r14 = &A[i][0], r15 = &B[k][0], r13 = &tmp[i][0]
	 * ========================================================= */
	xorl	%ebx, %ebx		/* i = 0 */
.Li1:
	/* ---- zero row i of tmp (contents are undefined) ---- */
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax		/* j = 0 */
.Lzv:
	cmpq	%r9, %rax
	jae	.Lzs
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lzv
.Lzs:
	cmpq	%rsi, %rax
	jae	.Lzd
	movq	$0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lzs
.Lzd:

	/* ---- accumulate over k: tmp[i][j] += (alpha*A[i][k]) * B[k][j] ---- */
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r10, %r15		/* r15 = &B[k][0] */
.Lk:
	cmpq	%rdx, %rbp
	jae	.Lkend

	vmovsd	(%r14,%rbp,8), %xmm2	/* A[i][k]             */
	vmulsd	%xmm0, %xmm2, %xmm2	/* s = alpha * A[i][k] */
	vbroadcastsd %xmm2, %ymm2	/* ymm2 = s */

	xorl	%eax, %eax		/* j = 0 */
.Lkv:
	cmpq	%r9, %rax
	jae	.Lks
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	(%r13,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lkv
.Lks:
	cmpq	%rsi, %rax
	jae	.Lkn
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm5
	vaddsd	(%r13,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lks
.Lkn:
	addq	$1, %rbp
	leaq	(%r15,%rsi,8), %r15	/* next row of B */
	jmp	.Lk
.Lkend:

	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rdx,8), %r14	/* next row of A   */
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jb	.Li1

	/* =========================================================
	 * Phase 2:  D = beta * D + tmp * C
	 *   rdi = ni, rsi = nj, rcx = nl
	 *   rbx = i, rbp = j, rax = l
	 *   r14 = &D[i][0], r15 = &C[j][0], r13 = &tmp[i][0]
	 * ========================================================= */
	movq	%r8, %r13		/* restart tmp at its base */
	movq	%r12, %r14		/* r14 = &D[i][0]          */
	movq	%rcx, %r9
	andq	$-4, %r9		/* r9 = nl & ~3 : vector limit for width nl */
	xorl	%ebx, %ebx		/* i = 0 */

.Li2:
	/* ---- D[i][:] *= beta ---- */
	xorl	%eax, %eax		/* l = 0 */
.Lbv:
	cmpq	%r9, %rax
	jae	.Lbs
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lbv
.Lbs:
	cmpq	%rcx, %rax
	jae	.Lbd
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lbs
.Lbd:

	/* ---- accumulate over j: D[i][l] += tmp[i][j] * C[j][l] ---- */
	xorl	%ebp, %ebp		/* j = 0 */
	movq	%r11, %r15		/* r15 = &C[j][0] */
.Lj:
	cmpq	%rsi, %rbp
	jae	.Ljend

	vbroadcastsd (%r13,%rbp,8), %ymm2	/* ymm2 = tmp[i][j] */

	xorl	%eax, %eax		/* l = 0 */
.Ljv:
	cmpq	%r9, %rax
	jae	.Ljs
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	(%r14,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Ljv
.Ljs:
	cmpq	%rcx, %rax
	jae	.Ljn
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm5
	vaddsd	(%r14,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Ljs
.Ljn:
	addq	$1, %rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of C */
	jmp	.Lj
.Ljend:

	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rcx,8), %r14	/* next row of D   */
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jb	.Li2

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
