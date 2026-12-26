/*  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D)
 *
 *  D = alpha*A*B*C + beta*D   (row-major, all sizes >= 1, no overlap)
 *
 *  GNU as, AT&T syntax, SysV AMD64 ABI, AVX/AVX2 (no AVX-512, no calls)
 *
 *  NOTE: for the VEX-encoded scalar/multiply forms the memory operand is
 *  always the *last* source operand, i.e. spelled first in AT&T order.
 *  Where a register source would be required the code loads into a
 *  register first and then does a register-only operation.
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* args: rdi=ni  rsi=nj  rdx=nk  rcx=nl   r8=tmp  r9=A
	 * stack at entry: 8(%rsp)=B  16(%rsp)=C  24(%rsp)=D
	 * xmm0=alpha, xmm1=beta
	 */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp		/* 6*8 + 32 = 80 below entry rsp */

	/* now: 88(%rsp)=B  96(%rsp)=C  104(%rsp)=D
	 * scratch: 0(%rsp)=alpha, 8(%rsp)=beta, 16(%rsp)/(24(%rsp) temps
	 */
	vmovsd	%xmm0, (%rsp)		/* keep alpha  */
	vmovsd	%xmm1, 8(%rsp)		/* keep beta   */
	vbroadcastsd	8(%rsp), %ymm3	/* ymm3 = beta broadcast (phase 2) */

	/* ============================================================
	 * Phase 1 :  tmp = alpha * (A * B)      (tmp is ni x nj)
	 * ============================================================ */
	leaq	(,%rsi,8), %r12		/* r12 = 8*nj  (row stride of tmp,B) */
	movq	%rsi, %r11
	andq	$-4, %r11		/* r11 = nj & ~3 (vector loop bound) */
	movq	88(%rsp), %r10		/* r10 = B base                      */
	movq	%r8, %r13		/* r13 -> tmp[i]                     */
	movq	%r9, %r14		/* r14 -> A[i]                       */
	xorq	%rbx, %rbx		/* i = 0                             */

.L_i1:
	cmpq	%rdi, %rbx
	jae	.L_p1_done

	/* ---- zero tmp[i][*] (its previous contents are undefined) ---- */
	xorq	%rax, %rax
	vxorpd	%ymm4, %ymm4, %ymm4
	cmpq	%r11, %rax
	jae	.L_z_sc
.L_z_vec:
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.L_z_vec
.L_z_sc:
	cmpq	%rsi, %rax
	jae	.L_z_done
	vxorpd	%xmm5, %xmm5, %xmm5
.L_z_sc_lp:
	vmovsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.L_z_sc_lp
.L_z_done:

	/* ---- tmp[i][j] += (alpha*A[i][k]) * B[k][j]  over k ---- */
	xorq	%rbp, %rbp		/* k = 0            */
	movq	%r10, %r15		/* r15 -> B[k]      */
.L_k1:
	cmpq	%rdx, %rbp
	jae	.L_k1_done

	/* s = alpha * A[i][k]; broadcast s into ymm2 */
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	/* reg-only multiply */
	vmovsd	%xmm2, 16(%rsp)
	vbroadcastsd	16(%rsp), %ymm2

	xorq	%rax, %rax
	cmpq	%r11, %rax
	jae	.L_j1_sc
.L_j1_vec:
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.L_j1_vec
.L_j1_sc:
	cmpq	%rsi, %rax
	jae	.L_j1_done
.L_j1_sc_lp:
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5	/* reg-only multiply */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.L_j1_sc_lp
.L_j1_done:

	addq	%r12, %r15		/* -> B[k+1]      */
	incq	%rbp
	jmp	.L_k1
.L_k1_done:

	addq	%r12, %r13		/* -> tmp[i+1]    */
	leaq	(%r14,%rdx,8), %r14	/* -> A[i+1]      */
	incq	%rbx
	jmp	.L_i1
.L_p1_done:

	/* ============================================================
	 * Phase 2 :  D = beta * D + tmp * C     (D is ni x nl)
	 * ============================================================ */
	leaq	(,%rcx,8), %rdx		/* rdx = 8*nl (row stride of D,C) */
	movq	%rcx, %r9
	andq	$-4, %r9		/* r9  = nl & ~3                  */
	movq	96(%rsp), %r10		/* r10 = C base                   */
	movq	104(%rsp), %r12		/* r12 = D base                   */
	movq	%r8, %r13		/* r13 -> tmp[i]                  */
	xorq	%rbx, %rbx		/* i = 0                          */

.L_i2:
	cmpq	%rdi, %rbx
	jae	.L_p2_done

	movq	%r12, %r14		/* r14 -> D[i] */

	/* ---- D[i][*] *= beta ---- */
	xorq	%rax, %rax
	cmpq	%r9, %rax
	jae	.L_b_sc
.L_b_vec:
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.L_b_vec
.L_b_sc:
	cmpq	%rcx, %rax
	jae	.L_b_done
.L_b_sc_lp:
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4	/* reg-only multiply */
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.L_b_sc_lp
.L_b_done:

	/* ---- D[i][l] += tmp[i][j] * C[j][l]  over j ---- */
	xorq	%rbp, %rbp		/* j = 0        */
	movq	%r10, %r15		/* r15 -> C[j]  */
.L_j2:
	cmpq	%rsi, %rbp
	jae	.L_j2_done

	/* ymm2 = broadcast of tmp[i][j] */
	vbroadcastsd	(%r13,%rbp,8), %ymm2

	xorq	%rax, %rax
	cmpq	%r9, %rax
	jae	.L_l2_sc
.L_l2_vec:
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r14,%rax,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.L_l2_vec
.L_l2_sc:
	cmpq	%rcx, %rax
	jae	.L_l2_done
.L_l2_sc_lp:
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5	/* reg-only multiply */
	vmovsd	(%r14,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.L_l2_sc_lp
.L_l2_done:

	addq	%rdx, %r15		/* -> C[j+1]  */
	incq	%rbp
	jmp	.L_j2
.L_j2_done:

	leaq	(%r13,%rsi,8), %r13	/* -> tmp[i+1] */
	addq	%rdx, %r12		/* -> D[i+1]   */
	incq	%rbx
	jmp	.L_i2
.L_p2_done:

	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
