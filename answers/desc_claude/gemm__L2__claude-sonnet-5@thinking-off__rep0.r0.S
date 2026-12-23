/* gemm.S
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * C = alpha * A * B + beta * C
 *
 * System V AMD64 calling convention:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 *
 * A: ni x nk, row-major, row stride nk
 * B: nk x nj, row-major, row stride nj
 * C: ni x nj, row-major, row stride nj
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp

	/* Save scalar args into callee-saved regs */
	movq	%rdi, %r12      /* ni */
	movq	%rsi, %r13      /* nj */
	movq	%rdx, %r14      /* nk */
	movq	%rcx, %r15      /* C */
	movq	%r8,  %rbp      /* A */
	/* r9 (B) needs to be preserved; move to another reg since we'll use r9 for scratch */
	movq	%r9,  %rbx      /* B */

	/* broadcast alpha, beta into ymm registers */
	vmovsd	%xmm0, %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm14   /* alpha broadcast */
	vbroadcastsd %xmm1, %ymm15   /* beta broadcast */

	testq	%r12, %r12
	jle	.Ldone
	testq	%r13, %r13
	jle	.Ldone
	testq	%r14, %r14
	jle	.Ldone

	xorq	%r10, %r10      /* i = 0 */

.Lrow_loop:
	/* row base pointers */
	/* C row: C + i*nj */
	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %r9     /* r9 = Crow pointer (scratch, C row base) */

	/* A row: A + i*nk */
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbp,%rax,8), %r11    /* r11 = Arow pointer */

	/* --- Step 1: scale C row by beta, or zero it if beta==0 handled generically --- */
	xorq	%rcx, %rcx      /* j = 0 */
.Lscale_loop:
	movq	%r13, %rax
	subq	%rcx, %rax
	cmpq	$4, %rax
	jl	.Lscale_tail
	vmovupd	(%r9,%rcx,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rcx,8)
	addq	$4, %rcx
	jmp	.Lscale_loop
.Lscale_tail:
	cmpq	%r13, %rcx
	jge	.Lscale_done
	vmovsd	(%r9,%rcx,8), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rcx,8)
	incq	%rcx
	jmp	.Lscale_tail
.Lscale_done:

	/* --- Step 2: accumulate alpha * A[i,:] * B into C row --- */
	xorq	%rcx, %rcx      /* k = 0 */
.Lk_loop:
	cmpq	%r14, %rcx
	jge	.Lk_done

	/* a_ik = A[i,k] ; scaled_a = alpha * a_ik */
	vmovsd	(%r11,%rcx,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0    /* xmm0 = alpha * A[i,k] (scalar) */
	vmovddup %xmm0, %xmm0
	vinsertf128 $1, %xmm0, %ymm0, %ymm1   /* broadcast to ymm1 (all 4 lanes) */

	/* Brow = B + k*nj */
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%rbx,%rax,8), %rax     /* rax = Brow pointer */

	xorq	%rdx, %rdx      /* j = 0 ; note rdx reused, nk already in r14 */
.Lj_loop:
	movq	%r13, %r8
	subq	%rdx, %r8
	cmpq	$4, %r8
	jl	.Lj_tail

	vmovupd	(%rax,%rdx,8), %ymm2    /* B[k, j..j+3] */
	vmulpd	%ymm1, %ymm2, %ymm2     /* scaled_a * B */
	vmovupd	(%r9,%rdx,8), %ymm3     /* C[i, j..j+3] */
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%r9,%rdx,8)

	addq	$4, %rdx
	jmp	.Lj_loop

.Lj_tail:
	cmpq	%r13, %rdx
	jge	.Lj_done
	vmovsd	(%rax,%rdx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r9,%rdx,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%r9,%rdx,8)
	incq	%rdx
	jmp	.Lj_tail

.Lj_done:
	incq	%rcx
	jmp	.Lk_loop

.Lk_done:
	incq	%r10
	cmpq	%r12, %r10
	jl	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gemm, .-gemm
