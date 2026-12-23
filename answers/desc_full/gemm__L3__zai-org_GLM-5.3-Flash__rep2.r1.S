/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 *   C := alpha * A*B + beta * C
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 * System V AMD64 params:
 *   ni  -> rdi,  nj -> rsi,  nk -> rdx
 *   alpha -> xmm0, beta -> xmm1
 *   C   -> rcx,  A -> r8,   B -> r9
 *
 * Strategy: process pairs of rows of A/C.  For a pair, iterate over
 * column blocks of the C row (width 8, 4, then scalar remainder);
 * for each block run a k-loop that keeps the (small) B column slice
 * in cache and accumulates into vector registers.  No FMA used
 * (only SSE2/AVX/AVX2), no calls, no AVX-512.
 */
	.text
	.globl	gemm
	.type	gemm, @function
	.p2align 4
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		/* r14 = rows remaining        */
	movq	%rsi, %rbp		/* rbp = nj                    */
	movq	%rdx, %r12		/* r12 = nk                    */
	movq	%rsi, %r15
	shlq	$3, %r15		/* r15 = nj*8  (C row stride)  */
	movq	%rdx, %rbx
	shlq	$3, %rbx		/* rbx = nk*8  (A row stride)  */
	movq	%r8, %rdi		/* rdi = current A row         */
	movq	%r9, %rsi		/* rsi = B base                */
	vbroadcastsd %xmm0, %ymm0	/* ymm0 = alpha                */
	vbroadcastsd %xmm1, %ymm1	/* ymm1 = beta                 */
	/* rcx = current C row (starts at C) */

.Lrow_loop:
	testq	%r14, %r14
	jz	.Ldone
	cmpq	$2, %r14
	jb	.Lsingle

	/* ---------------- rows (i, i+1) : 2 rows at a time ------------- */
	leaq	(%rcx,%r15), %r13	/* r13 = C row i+1             */
	xorl	%r10d, %r10d		/* r10 = byte column offset    */
	movq	%rbp, %r9		/* r9 = columns remaining      */

.Ltr_cols:
	cmpq	$8, %r9
	jb	.Ltr_try4

	/* ---- 2 rows x 8 columns ---- */
	vxorps	%ymm6, %ymm6, %ymm6
	vxorps	%ymm7, %ymm7, %ymm7
	vxorps	%ymm8, %ymm8, %ymm8
	vxorps	%ymm9, %ymm9, %ymm9
	movq	%rdi, %rax		/* A row i                     */
	leaq	(%rdi,%rbx), %r11	/* A row i+1                   */
	leaq	(%rsi,%r10), %rdx	/* B slice, col block j        */
	movq	%r12, %r8		/* k = nk                      */
.Ltr8_k:
	vmovupd	(%rdx), %ymm4		/* B[k, j..j+3]                */
	vbroadcastsd (%rax), %ymm2	/* A[i,k]                      */
	vbroadcastsd (%r11), %ymm3	/* A[i+1,k]                    */
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6	/* acc row0 lo += a0*b         */
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm8, %ymm8	/* acc row1 lo += a1*b         */
	vmovupd	32(%rdx), %ymm4		/* B[k, j+4..j+7]              */
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7	/* acc row0 hi += a0*b         */
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm9, %ymm9	/* acc row1 hi += a1*b         */
	addq	$8, %rax
	addq	$8, %r11
	addq	%r15, %rdx
	decq	%r8
	jnz	.Ltr8_k

	/* scale and add C */
	vmulpd	%ymm0, %ymm6, %ymm6
	vmulpd	%ymm0, %ymm7, %ymm7
	vmulpd	%ymm0, %ymm8, %ymm8
	vmulpd	%ymm0, %ymm9, %ymm9
	vmovupd	(%rcx,%r10), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx,%r10)
	vmovupd	32(%rcx,%r10), %ymm5
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmovupd	%ymm7, 32(%rcx,%r10)
	vmovupd	(%r13,%r10), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	vmovupd	%ymm8, (%r13,%r10)
	vmovupd	32(%r13,%r10), %ymm5
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm9, %ymm9
	vmovupd	%ymm9, 32(%r13,%r10)
	addq	$64, %r10
	subq	$8, %r9
	jmp	.Ltr_cols

.Ltr_try4:
	cmpq	$4, %r9
	jb	.Ltr_scol

	/* ---- 2 rows x 4 columns ---- */
	vxorps	%ymm6, %ymm6, %ymm6
	vxorps	%ymm8, %ymm8, %ymm8
	movq	%rdi, %rax
	leaq	(%rdi,%rbx), %r11
	leaq	(%rsi,%r10), %rdx
	movq	%r12, %r8
.Ltr4_k:
	vmovupd	(%rdx), %ymm4
	vbroadcastsd (%rax), %ymm2
	vbroadcastsd (%r11), %ymm3
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm8, %ymm8
	addq	$8, %rax
	addq	$8, %r11
	addq	%r15, %rdx
	decq	%r8
	jnz	.Ltr4_k

	vmulpd	%ymm0, %ymm6, %ymm6
	vmulpd	%ymm0, %ymm8, %ymm8
	vmovupd	(%rcx,%r10), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx,%r10)
	vmovupd	(%r13,%r10), %ymm5
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm8, %ymm8
	vmovupd	%ymm8, (%r13,%r10)
	addq	$32, %r10
	subq	$4, %r9
	jmp	.Ltr_cols

	/* ---- scalar tail columns: 1..3 columns, both rows ---- */
.Ltr_scol:
	leaq	(%rdi,%rbx), %r11	/* A row i+1                   */
	vxorps	%xmm4, %xmm4, %xmm4	/* acc0 = 0                    */
	vxorps	%xmm7, %xmm7, %xmm7	/* acc1 = 0                    */
	movq	%rdi, %rax
	leaq	(%rsi,%r10), %rdx
	movq	%r12, %r8
.Ltrsk:
	vmovsd	(%rdx), %xmm6		/* b = B[k,j]                  */
	vmulsd	(%rax), %xmm6, %xmm5	/* a0*b                        */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r11), %xmm6, %xmm5	/* a1*b                        */
	vaddsd	%xmm5, %xmm7, %xmm7
	addq	$8, %rax
	addq	$8, %r11
	addq	%r15, %rdx
	decq	%r8
	jnz	.Ltrsk

	vmulsd	%xmm0, %xmm4, %xmm4	/* alpha * sum0                */
	vmulsd	(%rcx,%r10), %xmm1, %xmm5 /* beta * C[i,j]           */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%r10)
	vmulsd	%xmm0, %xmm7, %xmm7
	vmulsd	(%r13,%r10), %xmm1, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7
	vmovsd	%xmm7, (%r13,%r10)
	addq	$8, %r10
	decq	%r9
	jnz	.Ltr_scol

	/* advance to next row pair */
	addq	%rbx, %rdi
	addq	%rbx, %rdi		/* A row ptr += 2*nk*8         */
	addq	%r15, %rcx		/* rcx  = C row i+1            */
	leaq	(%rcx,%r15,2), %r13	/* r13  = C row i+3            */
	addq	%r15, %rcx		/* rcx  = C row i+2            */
	subq	$2, %r14
	jmp	.Lrow_loop

	/* ---------------- single (last) row ----------------------------- */
.Lsingle:
	xorl	%r10d, %r10d
	movq	%rbp, %r9

.Lsr_cols:
	cmpq	$8, %r9
	jb	.Lsr_try4

	/* ---- 1 row x 8 columns ---- */
	vxorps	%ymm6, %ymm6, %ymm6
	vxorps	%ymm7, %ymm7, %ymm7
	movq	%rdi, %rax
	leaq	(%rsi,%r10), %rdx
	movq	%r12, %r8
.Lsr8_k:
	vmovupd	(%rdx), %ymm4
	vbroadcastsd (%rax), %ymm2
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	32(%rdx), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	addq	$8, %rax
	addq	%r15, %rdx
	decq	%r8
	jnz	.Lsr8_k

	vmulpd	%ymm0, %ymm6, %ymm6
	vmulpd	%ymm0, %ymm7, %ymm7
	vmovupd	(%rcx,%r10), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx,%r10)
	vmovupd	32(%rcx,%r10), %ymm5
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmovupd	%ymm7, 32(%rcx,%r10)
	addq	$64, %r10
	subq	$8, %r9
	jmp	.Lsr_cols

.Lsr_try4:
	cmpq	$4, %r9
	jb	.Lsr_scol

	/* ---- 1 row x 4 columns ---- */
	vxorps	%ymm6, %ymm6, %ymm6
	movq	%rdi, %rax
	leaq	(%rsi,%r10), %rdx
	movq	%r12, %r8
.Lsr4_k:
	vmovupd	(%rdx), %ymm4
	vbroadcastsd (%rax), %ymm2
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	addq	$8, %rax
	addq	%r15, %rdx
	decq	%r8
	jnz	.Lsr4_k

	vmulpd	%ymm0, %ymm6, %ymm6
	vmovupd	(%rcx,%r10), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx,%r10)
	addq	$32, %r10
	subq	$4, %r9
	jmp	.Lsr_cols

	/* ---- scalar column tail, single row ---- */
.Lsr_scol:
	vxorps	%xmm4, %xmm4, %xmm4
	movq	%rdi, %rax
	leaq	(%rsi,%r10), %rdx
	movq	%r12, %r8
.Lsrsk:
	vmovsd	(%rdx), %xmm6
	vmulsd	(%rax), %xmm6, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	addq	$8, %rax
	addq	%r15, %rdx
	decq	%r8
	jnz	.Lsrsk

	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	(%rcx,%r10), %xmm1, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%r10)
	addq	$8, %r10
	decq	%r9
	jnz	.Lsr_scol

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section .note.GNU-stack,"",@progbits
