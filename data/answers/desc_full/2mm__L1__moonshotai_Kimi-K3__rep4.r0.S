/* mm2 - PolyBench-style two matrix multiplications, x86-64, System V ABI.
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]          (ni x nj)
 *   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k]*C[k][j] (ni x nl)
 *
 * Register use:
 *   rdi = ni        rsi = nj        rdx = nk        rcx = nl
 *   r8  = tmp row pointer (advanced by nj*8 per row)
 *   r9  = A   row pointer (advanced by nk*8 per row)
 *   rbx = D   row pointer (advanced by nl*8 per row)
 *   r10 = B base    r11 = C base    rbp = current row of B / C
 *   r12 = i         r15 = k         rax = j (inner index)
 *   r13 = nj & -4   r14 = nl & -4   (vector-loop bounds)
 *   ymm14 = alpha x4, ymm15 = beta x4
 *
 * Accumulation over k is done sequentially with separate multiply and
 * add, so each element sees exactly the same IEEE rounding a plain
 * scalar loop would produce (just processed 4 columns at a time).
 * Requires AVX2 (for vbroadcastsd on registers).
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

	/* stack arguments (return address + 6 saved regs above them) */
	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %rbx		/* D (row pointer) */

	vbroadcastsd	%xmm0, %ymm14	/* alpha in all 4 lanes */
	vbroadcastsd	%xmm1, %ymm15	/* beta  in all 4 lanes */

	movq	%rsi, %r13
	andq	$-4, %r13		/* nj4 = nj & ~3 */
	movq	%rcx, %r14
	andq	$-4, %r14		/* nl4 = nl & ~3 */

	xorl	%r12d, %r12d		/* i = 0 */

.Lrow:
/* ------------------------------------------------------------------ */
/* Phase 1: tmp[i][:] = sum_k A[i][k]*B[k][:]                          */
/* ------------------------------------------------------------------ */
	/* k = 0: pure store, tmp[i][j] = A[i][0]*B[0][j] */
	vbroadcastsd	(%r9), %ymm2
	movq	%r10, %rbp		/* &B[0][0] */
	xorl	%eax, %eax		/* j = 0 */
	cmpq	%r13, %rax
	jae	2f
1:
	vmovupd	(%rbp,%rax,8), %ymm3	/* B[0][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r13, %rax
	jb	1b
2:
	cmpq	%rsi, %rax
	jae	4f
3:
	vmovsd	(%rbp,%rax,8), %xmm3	/* scalar tail */
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	3b
4:

	/* k = 1 .. nk-1: tmp[i][j] += A[i][k]*B[k][j] */
	movq	$1, %r15
	cmpq	%rdx, %r15
	jae	.Lp1scale
	leaq	(%r10,%rsi,8), %rbp	/* &B[1][0] */
.Lp1k:
	vbroadcastsd	(%r9,%r15,8), %ymm2	/* A[i][k] x4 */
	xorl	%eax, %eax
	cmpq	%r13, %rax
	jae	2f
1:
	vmovupd	(%rbp,%rax,8), %ymm3	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3	/* round product first */
	vmovupd	(%r8,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3	/* then add */
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r13, %rax
	jb	1b
2:
	cmpq	%rsi, %rax
	jae	4f
3:
	vmovsd	(%rbp,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r8,%rax,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	3b
4:
	addq	$1, %r15
	leaq	(%rbp,%rsi,8), %rbp	/* next row of B */
	cmpq	%rdx, %r15
	jb	.Lp1k

	/* tmp[i][:] *= alpha */
.Lp1scale:
	xorl	%eax, %eax
	cmpq	%r13, %rax
	jae	2f
1:
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	%ymm14, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r13, %rax
	jb	1b
2:
	cmpq	%rsi, %rax
	jae	4f
3:
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	3b
4:

/* ------------------------------------------------------------------ */
/* Phase 2: D[i][:] = beta*D[i][:] + sum_k tmp[i][k]*C[k][:]           */
/* ------------------------------------------------------------------ */
	/* D[i][:] *= beta */
	xorl	%eax, %eax
	cmpq	%r14, %rax
	jae	2f
1:
	vmovupd	(%rbx,%rax,8), %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm3, (%rbx,%rax,8)
	addq	$4, %rax
	cmpq	%r14, %rax
	jb	1b
2:
	cmpq	%rcx, %rax
	jae	4f
3:
	vmovsd	(%rbx,%rax,8), %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vmovsd	%xmm3, (%rbx,%rax,8)
	addq	$1, %rax
	cmpq	%rcx, %rax
	jb	3b
4:

	/* k = 0 .. nj-1: D[i][j] += tmp[i][k]*C[k][j] */
	xorl	%r15d, %r15d
	cmpq	%rsi, %r15
	jae	.Lp2done
	movq	%r11, %rbp		/* &C[0][0] */
.Lp2k:
	vbroadcastsd	(%r8,%r15,8), %ymm2	/* tmp[i][k] x4 */
	xorl	%eax, %eax
	cmpq	%r14, %rax
	jae	2f
1:
	vmovupd	(%rbp,%rax,8), %ymm3	/* C[k][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rbx,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rbx,%rax,8)
	addq	$4, %rax
	cmpq	%r14, %rax
	jb	1b
2:
	cmpq	%rcx, %rax
	jae	4f
3:
	vmovsd	(%rbp,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rbx,%rax,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rbx,%rax,8)
	addq	$1, %rax
	cmpq	%rcx, %rax
	jb	3b
4:
	addq	$1, %r15
	leaq	(%rbp,%rcx,8), %rbp	/* next row of C */
	cmpq	%rsi, %r15
	jb	.Lp2k
.Lp2done:

	/* advance to next row */
	leaq	(%r8,%rsi,8), %r8	/* tmp row += nj */
	leaq	(%r9,%rdx,8), %r9	/* A   row += nk */
	leaq	(%rbx,%rcx,8), %rbx	/* D   row += nl */
	addq	$1, %r12
	cmpq	%rdi, %r12
	jb	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
