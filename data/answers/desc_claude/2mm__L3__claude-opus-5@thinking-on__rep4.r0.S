/* call-id: 516872 */
/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   tmp = alpha * A * B      (ni x nj)
   D   = tmp * C + beta * D (ni x nl)
*/
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	movq	%rdi, %r12		/* ni    */
	movq	%rsi, %r13		/* nj    */
	movq	%rdx, %r14		/* nk    */
	movq	%rcx, %r15		/* nl    */
	movq	%r8,  %rbx		/* tmp   */
	movq	%r9,  %rbp		/* A     */
	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta  */
	movq	88(%rsp), %rax		/* B     */
	movq	%rax, (%rsp)
	movq	96(%rsp), %rax		/* C     */
	movq	%rax, 8(%rsp)
	movq	104(%rsp), %rax		/* D     */
	movq	%rax, 16(%rsp)

/* ---------------- phase 1: tmp = alpha * A * B ---------------- */
	movq	%r13, %rdx
	andq	$-4, %rdx		/* nj rounded down to 4  */
	movq	%r13, %r8
	andq	$-16, %r8		/* nj rounded down to 16 */

	movq	%rbx, %rdi		/* tmp row pointer */
	movq	%rbp, %rsi		/* A   row pointer */
	xorq	%r10, %r10		/* i = 0 */
.L1_i:
	cmpq	%r12, %r10
	jge	.L1_end

	/* zero the tmp row */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rcx, %rcx
.L1_z4:
	cmpq	%rdx, %rcx
	jge	.L1_z1
	vmovupd	%ymm0, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.L1_z4
.L1_z1:
	cmpq	%r13, %rcx
	jge	.L1_zdone
	vmovsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.L1_z1
.L1_zdone:

	movq	(%rsp), %rax		/* B base */
	xorq	%r11, %r11		/* k = 0  */
.L1_k:
	cmpq	%r14, %r11
	jge	.L1_kend
	vmulsd	(%rsi,%r11,8), %xmm14, %xmm1	/* alpha * A[i][k] */
	vbroadcastsd %xmm1, %ymm1
	xorq	%rcx, %rcx
.L1_j16:
	cmpq	%r8, %rcx
	jge	.L1_j4
	vmovupd	(%rax,%rcx,8), %ymm2
	vmovupd	32(%rax,%rcx,8), %ymm3
	vmovupd	64(%rax,%rcx,8), %ymm4
	vmovupd	96(%rax,%rcx,8), %ymm5
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	(%rdi,%rcx,8), %ymm2, %ymm2
	vaddpd	32(%rdi,%rcx,8), %ymm3, %ymm3
	vaddpd	64(%rdi,%rcx,8), %ymm4, %ymm4
	vaddpd	96(%rdi,%rcx,8), %ymm5, %ymm5
	vmovupd	%ymm2, (%rdi,%rcx,8)
	vmovupd	%ymm3, 32(%rdi,%rcx,8)
	vmovupd	%ymm4, 64(%rdi,%rcx,8)
	vmovupd	%ymm5, 96(%rdi,%rcx,8)
	addq	$16, %rcx
	jmp	.L1_j16
.L1_j4:
	cmpq	%rdx, %rcx
	jge	.L1_j1
	vmovupd	(%rax,%rcx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdi,%rcx,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.L1_j4
.L1_j1:
	cmpq	%r13, %rcx
	jge	.L1_jend
	vmovsd	(%rax,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdi,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.L1_j1
.L1_jend:
	leaq	(%rax,%r13,8), %rax	/* next row of B */
	incq	%r11
	jmp	.L1_k
.L1_kend:
	leaq	(%rdi,%r13,8), %rdi	/* next row of tmp */
	leaq	(%rsi,%r14,8), %rsi	/* next row of A   */
	incq	%r10
	jmp	.L1_i
.L1_end:

/* ---------------- phase 2: D = tmp * C + beta * D ---------------- */
	movq	%r15, %rdx
	andq	$-4, %rdx		/* nl rounded down to 4  */
	movq	%r15, %r8
	andq	$-16, %r8		/* nl rounded down to 16 */

	movq	16(%rsp), %rdi		/* D   row pointer */
	movq	%rbx, %rsi		/* tmp row pointer */
	xorq	%r10, %r10		/* i = 0 */
.L2_i:
	cmpq	%r12, %r10
	jge	.L2_end

	/* D row *= beta */
	vbroadcastsd %xmm15, %ymm0
	xorq	%rcx, %rcx
.L2_b4:
	cmpq	%rdx, %rcx
	jge	.L2_b1
	vmovupd	(%rdi,%rcx,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.L2_b4
.L2_b1:
	cmpq	%r15, %rcx
	jge	.L2_bdone
	vmovsd	(%rdi,%rcx,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.L2_b1
.L2_bdone:

	movq	8(%rsp), %rax		/* C base */
	xorq	%r11, %r11		/* k = 0  */
.L2_k:
	cmpq	%r13, %r11
	jge	.L2_kend
	vbroadcastsd (%rsi,%r11,8), %ymm1	/* tmp[i][k] */
	xorq	%rcx, %rcx
.L2_j16:
	cmpq	%r8, %rcx
	jge	.L2_j4
	vmovupd	(%rax,%rcx,8), %ymm2
	vmovupd	32(%rax,%rcx,8), %ymm3
	vmovupd	64(%rax,%rcx,8), %ymm4
	vmovupd	96(%rax,%rcx,8), %ymm5
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	(%rdi,%rcx,8), %ymm2, %ymm2
	vaddpd	32(%rdi,%rcx,8), %ymm3, %ymm3
	vaddpd	64(%rdi,%rcx,8), %ymm4, %ymm4
	vaddpd	96(%rdi,%rcx,8), %ymm5, %ymm5
	vmovupd	%ymm2, (%rdi,%rcx,8)
	vmovupd	%ymm3, 32(%rdi,%rcx,8)
	vmovupd	%ymm4, 64(%rdi,%rcx,8)
	vmovupd	%ymm5, 96(%rdi,%rcx,8)
	addq	$16, %rcx
	jmp	.L2_j16
.L2_j4:
	cmpq	%rdx, %rcx
	jge	.L2_j1
	vmovupd	(%rax,%rcx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdi,%rcx,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.L2_j4
.L2_j1:
	cmpq	%r15, %rcx
	jge	.L2_jend
	vmovsd	(%rax,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdi,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.L2_j1
.L2_jend:
	leaq	(%rax,%r15,8), %rax	/* next row of C */
	incq	%r11
	jmp	.L2_k
.L2_kend:
	leaq	(%rdi,%r15,8), %rdi	/* next row of D   */
	leaq	(%rsi,%r13,8), %rsi	/* next row of tmp */
	incq	%r10
	jmp	.L2_i
.L2_end:
	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
