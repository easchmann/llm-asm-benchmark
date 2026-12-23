/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 *   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
 *
 *   A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 * Arguments:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy: register blocked kernel, 4 rows of C x 8 columns of C held in
 * 8 ymm accumulators, k is the inner loop (so B is streamed once per tile
 * and C is touched only once per tile).  Tails are handled with 4-wide and
 * scalar tiles, and with single-row kernels.
 *
 * Register usage inside the kernels:
 *   rbp = nj*8      (row stride of C and of B, in bytes)
 *   r15 = nk*8      (row stride of A, in bytes)
 *   rdi = 3*nj*8
 *   r11 = 3*nk*8
 *   rsi = nj,  rdx = nk
 *   r9  = B base pointer
 *   r12 = number of C rows left
 *   r13 = &C[i][0]  (current row block)
 *   r14 = &A[i][0]  (current row block)
 *   rax = &C[i][j]  (current tile)
 *   r8  = number of columns left in this row block
 *   rbx = &B[k][j]  (k loop)
 *   rcx = &A[i][k]  (k loop)
 *   r10 = number of k steps left
 *   ymm14 = alpha broadcast, ymm15 = beta broadcast
 */

	.text
	.globl	gemm
	.type	gemm, @function

/* ------------------------------------------------------------------ */
/* One tile: \mr rows (4 or 1) by \nr columns (8, 4 or 1).            */
/* Advances rax by \nr*8 and subtracts \nr from r8 at the end.        */
/* ------------------------------------------------------------------ */
.macro	TILE	mr, nr

	/* ---- clear accumulators ---- */
.if \nr == 8
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
.if \mr == 4
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
.endif
.elseif \nr == 4
	vxorpd	%ymm0, %ymm0, %ymm0
.if \mr == 4
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm6, %ymm6, %ymm6
.endif
.else
	vxorpd	%xmm0, %xmm0, %xmm0
.if \mr == 4
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm6, %xmm6, %xmm6
.endif
.endif

	/* ---- set up pointers for the k loop ---- */
	mov	%r14, %rcx		/* &A[i][0]              */
	mov	%rax, %rbx
	sub	%r13, %rbx		/* j*8                   */
	add	%r9,  %rbx		/* &B[0][j]              */
	mov	%rdx, %r10		/* k counter             */

	.p2align 4
1:
.if \nr == 8
	vmovupd	(%rbx), %ymm8
	vmovupd	32(%rbx), %ymm9
	vbroadcastsd (%rcx), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vmulpd	%ymm9,  %ymm10, %ymm12
	vaddpd	%ymm11, %ymm0,  %ymm0
	vaddpd	%ymm12, %ymm1,  %ymm1
.if \mr == 4
	vbroadcastsd (%rcx,%r15), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vmulpd	%ymm9,  %ymm10, %ymm12
	vaddpd	%ymm11, %ymm2,  %ymm2
	vaddpd	%ymm12, %ymm3,  %ymm3
	vbroadcastsd (%rcx,%r15,2), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vmulpd	%ymm9,  %ymm10, %ymm12
	vaddpd	%ymm11, %ymm4,  %ymm4
	vaddpd	%ymm12, %ymm5,  %ymm5
	vbroadcastsd (%rcx,%r11), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vmulpd	%ymm9,  %ymm10, %ymm12
	vaddpd	%ymm11, %ymm6,  %ymm6
	vaddpd	%ymm12, %ymm7,  %ymm7
.endif

.elseif \nr == 4
	vmovupd	(%rbx), %ymm8
	vbroadcastsd (%rcx), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vaddpd	%ymm11, %ymm0,  %ymm0
.if \mr == 4
	vbroadcastsd (%rcx,%r15), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vaddpd	%ymm11, %ymm2,  %ymm2
	vbroadcastsd (%rcx,%r15,2), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vaddpd	%ymm11, %ymm4,  %ymm4
	vbroadcastsd (%rcx,%r11), %ymm10
	vmulpd	%ymm8,  %ymm10, %ymm11
	vaddpd	%ymm11, %ymm6,  %ymm6
.endif

.else					/* \nr == 1 : scalar */
	vmovsd	(%rbx), %xmm8
	vmulsd	(%rcx), %xmm8, %xmm11
	vaddsd	%xmm11, %xmm0, %xmm0
.if \mr == 4
	vmulsd	(%rcx,%r15), %xmm8, %xmm11
	vaddsd	%xmm11, %xmm2, %xmm2
	vmulsd	(%rcx,%r15,2), %xmm8, %xmm11
	vaddsd	%xmm11, %xmm4, %xmm4
	vmulsd	(%rcx,%r11), %xmm8, %xmm11
	vaddsd	%xmm11, %xmm6, %xmm6
.endif
.endif
	add	$8, %rcx		/* next element of A row */
	add	%rbp, %rbx		/* next row of B         */
	dec	%r10
	jnz	1b

	/* ---- C = beta*C + alpha*acc ---- */
.if \nr == 8
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	(%rax),   %ymm15, %ymm8
	vmulpd	32(%rax), %ymm15, %ymm9
	vaddpd	%ymm8, %ymm0, %ymm0
	vaddpd	%ymm9, %ymm1, %ymm1
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)
.if \mr == 4
	vmulpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm3, %ymm3
	vmulpd	(%rax,%rbp),   %ymm15, %ymm8
	vmulpd	32(%rax,%rbp), %ymm15, %ymm9
	vaddpd	%ymm8, %ymm2, %ymm2
	vaddpd	%ymm9, %ymm3, %ymm3
	vmovupd	%ymm2, (%rax,%rbp)
	vmovupd	%ymm3, 32(%rax,%rbp)

	vmulpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm14, %ymm5, %ymm5
	vmulpd	(%rax,%rbp,2),   %ymm15, %ymm8
	vmulpd	32(%rax,%rbp,2), %ymm15, %ymm9
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm9, %ymm5, %ymm5
	vmovupd	%ymm4, (%rax,%rbp,2)
	vmovupd	%ymm5, 32(%rax,%rbp,2)

	vmulpd	%ymm14, %ymm6, %ymm6
	vmulpd	%ymm14, %ymm7, %ymm7
	vmulpd	(%rax,%rdi),   %ymm15, %ymm8
	vmulpd	32(%rax,%rdi), %ymm15, %ymm9
	vaddpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm9, %ymm7, %ymm7
	vmovupd	%ymm6, (%rax,%rdi)
	vmovupd	%ymm7, 32(%rax,%rdi)
.endif

.elseif \nr == 4
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	(%rax), %ymm15, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
.if \mr == 4
	vmulpd	%ymm14, %ymm2, %ymm2
	vmulpd	(%rax,%rbp), %ymm15, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax,%rbp)

	vmulpd	%ymm14, %ymm4, %ymm4
	vmulpd	(%rax,%rbp,2), %ymm15, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm4, (%rax,%rbp,2)

	vmulpd	%ymm14, %ymm6, %ymm6
	vmulpd	(%rax,%rdi), %ymm15, %ymm8
	vaddpd	%ymm8, %ymm6, %ymm6
	vmovupd	%ymm6, (%rax,%rdi)
.endif

.else					/* \nr == 1 */
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	(%rax), %xmm15, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
.if \mr == 4
	vmulsd	%xmm14, %xmm2, %xmm2
	vmulsd	(%rax,%rbp), %xmm15, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%rbp)

	vmulsd	%xmm14, %xmm4, %xmm4
	vmulsd	(%rax,%rbp,2), %xmm15, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax,%rbp,2)

	vmulsd	%xmm14, %xmm6, %xmm6
	vmulsd	(%rax,%rdi), %xmm15, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	%xmm6, (%rax,%rdi)
.endif
.endif
	add	$(\nr*8), %rax
	sub	$\nr, %r8
.endm

/* ------------------------------------------------------------------ */
/* Sweep all columns for a block of \mr rows (4 or 1).                */
/* ------------------------------------------------------------------ */
.macro	ROWBLOCK	mr
	mov	%r13, %rax		/* &C[i][0] */
	mov	%rsi, %r8		/* columns left */

	cmp	$8, %r8
	jb	20f
	.p2align 4
10:
	TILE	\mr, 8
	cmp	$8, %r8
	jae	10b
20:
	cmp	$4, %r8
	jb	30f
	TILE	\mr, 4
30:
	test	%r8, %r8
	jz	50f
	.p2align 4
40:
	TILE	\mr, 1
	jnz	40b
50:
.endm

/* ------------------------------------------------------------------ */

	.p2align 4
gemm:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	vbroadcastsd %xmm0, %ymm14	/* alpha */
	vbroadcastsd %xmm1, %ymm15	/* beta  */

	mov	%rdi, %r12		/* rows left        */
	mov	%rcx, %r13		/* C                */
	mov	%r8,  %r14		/* A                */

	mov	%rsi, %rbp
	shl	$3, %rbp		/* nj*8             */
	mov	%rdx, %r15
	shl	$3, %r15		/* nk*8             */
	lea	(%rbp,%rbp,2), %rdi	/* 3*nj*8           */
	lea	(%r15,%r15,2), %r11	/* 3*nk*8           */

	cmp	$4, %r12
	jb	.Ltail

	.p2align 4
.Lrow4:
	ROWBLOCK 4
	lea	(%r13,%rbp,4), %r13	/* C += 4 rows */
	lea	(%r14,%r15,4), %r14	/* A += 4 rows */
	sub	$4, %r12
	cmp	$4, %r12
	jae	.Lrow4

.Ltail:
	test	%r12, %r12
	jz	.Ldone

	.p2align 4
.Lrow1:
	ROWBLOCK 1
	add	%rbp, %r13
	add	%r15, %r14
	dec	%r12
	jnz	.Lrow1

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
