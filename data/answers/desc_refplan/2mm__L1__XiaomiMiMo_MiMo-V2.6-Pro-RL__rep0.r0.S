/* mm2 -- tmp = alpha * A * B;  D = beta * D + tmp * C
 *
 * Registers (System V):  rdi=ni  rsi=nj  rdx=nk  rcx=nl
 *                        r8=tmp  r9=A    xmm0=alpha  xmm1=beta
 *                        B, C and D are on the stack (8/16/24(%rsp) at entry).
 * Callee-saved rbx, rbp, r12-r15 are pushed (48 bytes), so B, C and D are at
 * 56, 64 and 72(%rsp) while the function runs.
 *
 * Each output element accumulates its products in increasing order of the
 * summation index, using separate multiply and add (no FMA).  alpha (resp.
 * beta*D) is applied to the finished sum, so the results are exactly
 *      tmp[i][j] = alpha * (sum_k A[i][k]*B[k][j])
 *      D[i][l]   = beta * D[i][l] + (sum_k tmp[i][k]*C[k][l])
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

	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %r12		/* D */

	vbroadcastsd	%xmm0, %ymm6		/* ymm6 = alpha (4 lanes) */
	vbroadcastsd	%xmm1, %ymm3		/* ymm3 = beta  (4 lanes) */

	/* ------------------ phase 1 : tmp = alpha * A * B ------------------ */

	movq	%r9, %r14		/* r14 = A[i][k] pointer */
	movq	%r8, %r13		/* r13 = row i of tmp */
	movq	%rsi, %r9
	andq	$-4, %r9		/* r9 = nj & ~3 (4-wide bound) */

	xorl	%ebx, %ebx		/* i = 0 */
.Lrow1:
	/* clear tmp[i][0..nj)  (tmp is undefined on entry) */
	vpxor	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax
	cmpq	%r9, %rax
	jae	.Lz_tail
.Lz_vec:
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Lz_vec
.Lz_tail:
	cmpq	%rsi, %rax
	jae	.Lz_done
.Lz_scal:
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lz_scal
.Lz_done:

	movq	%r10, %r15		/* r15 = row k of B */
	xorl	%ebp, %ebp		/* k = 0 */
.Lk1:
	vbroadcastsd	(%r14), %ymm2		/* A[i][k] */
	xorl	%eax, %eax
	cmpq	%r9, %rax
	jae	.Lj_tail
.Lj_vec:
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5		/* A[i][k]*B[k][j] */
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Lj_vec
.Lj_tail:
	cmpq	%rsi, %rax
	jae	.Lk1_next
.Lj_scal:
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lj_scal
.Lk1_next:
	addq	$8, %r14		/* A[i][k+1] */
	leaq	(%r15,%rsi,8), %r15	/* next row of B */
	incq	%rbp
	cmpq	%rdx, %rbp
	jb	.Lk1

	/* tmp[i][*] = alpha * tmp[i][*] */
	xorl	%eax, %eax
	cmpq	%r9, %rax
	jae	.La_tail
.La_vec:
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.La_vec
.La_tail:
	cmpq	%rsi, %rax
	jae	.La_done
.La_scal:
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.La_scal
.La_done:
	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lrow1

	/* ------------------ phase 2 : D = beta * D + tmp * C ---------------- */

	movq	%r8, %r13		/* r13 = row i of tmp */
	movq	%r12, %r14		/* r14 = row i of D */
	movq	%rcx, %r9
	andq	$-4, %r9		/* r9 = nl & ~3 */

	xorl	%ebx, %ebx		/* i = 0 */
.Lrow2:
	xorl	%eax, %eax		/* l = 0 */
.Ll4:
	cmpq	%r9, %rax
	jae	.Ll_tail

	leaq	(%r11,%rax,8), %r15	/* &C[0][l] */
	vpxor	%ymm4, %ymm4, %ymm4	/* acc = 0 */
	xorl	%ebp, %ebp		/* k = 0 */
.Lk2:
	vbroadcastsd	(%r13,%rbp,8), %ymm2	/* tmp[i][k] */
	vmovupd	(%r15), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	leaq	(%r15,%rcx,8), %r15	/* next row of C */
	incq	%rbp
	cmpq	%rsi, %rbp
	jb	.Lk2

	vmovupd	(%r14,%rax,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5	/* beta * D[i][l..l+3] */
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Ll4

.Ll_tail:
	cmpq	%rcx, %rax
	jae	.Lrow2_next
.Ll1:
	leaq	(%r11,%rax,8), %r15	/* &C[0][l] */
	vpxor	%xmm4, %xmm4, %xmm4	/* acc = 0 */
	xorl	%ebp, %ebp		/* k = 0 */
.Lk2s:
	vmovsd	(%r13,%rbp,8), %xmm2	/* tmp[i][k] */
	vmovsd	(%r15), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	leaq	(%r15,%rcx,8), %r15	/* next row of C */
	incq	%rbp
	cmpq	%rsi, %rbp
	jb	.Lk2s

	vmovsd	(%r14,%rax,8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5	/* beta * D[i][l] */
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r14,%rax,8)

	incq	%rax
	cmpq	%rcx, %rax
	jb	.Ll1

.Lrow2_next:
	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rcx,8), %r14	/* next row of D */
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lrow2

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
