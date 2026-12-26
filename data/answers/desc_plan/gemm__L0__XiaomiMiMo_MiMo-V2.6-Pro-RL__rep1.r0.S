	.file	"gemm.s"
	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV ABI:  rdi = ni, rsi = nj, rdx = nk,
#            xmm0 = alpha, xmm1 = beta, rcx = C, r8 = A, r9 = B
#
# Result: C[i][j] = beta*C[i][j] + sum_k ((alpha*A[i][k]) * B[k][j])
# with exactly the same sequence of double precision operations
# (one multiply for beta, then per k: multiply A by alpha, multiply by B,
#  add to C, in increasing k).  No FMA is used, all accesses are unaligned,
# nothing outside the arrays is touched.

gemm:
	/* ---- prologue : save callee-saved registers, align stack ---- */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp		/* rsp 16-byte aligned, 3 scratch slots */

	/*
	 * stack layout (fixed for the whole call):
	 *   0(%rsp)  : phase flag (0 = back to 4-row block loop, 1 = finished)
	 *   8(%rsp)  : unused
	 *   16(%rsp) : nk (k-loop trip count)
	 *
	 * register layout (values that live across the kernels):
	 *   r12 = nj*8  - row byte stride of B and C
	 *   r13 = nk*8  - row byte stride of A
	 *   rbp = B base pointer
	 *   r14 = A pointer of the current row block
	 *   r15 = C pointer of the current row block
	 *   rbx = rows still to process
	 *   xmm12 = alpha      ymm13 = beta broadcast in 4 lanes
	 */
	movq	%rdx, 16(%rsp)		/* nk */
	movq	%rsi, %r12
	shlq	$3, %r12		/* r12 = nj*8 */
	movq	%rdx, %r13
	shlq	$3, %r13		/* r13 = nk*8 */
	movq	%r9, %rbp		/* B */
	movq	%rdi, %rbx		/* rows = ni */
	movq	%r8, %r14		/* A */
	movq	%rcx, %r15		/* C */
	vmovapd	%xmm0, %xmm12		/* alpha (kept for the whole call) */
	vbroadcastsd %xmm1, %ymm13	/* beta in all 4 lanes */

/* ================= row block loop : 4 rows at a time ================= */
.Lrows:
	cmpq	$4, %rbx
	jb	.Ltail

	movq	%r15, %rdi		/* C pointer of the first 8-col chunk */
	movq	%rbp, %rsi		/* B pointer of the first 8-col chunk */

.Lk48_chunk:
	movq	%r12, %r11
	andq	$-64, %r11		/* (nj & ~7)*8 = length of 8-col region */
	addq	%r15, %r11		/* limit pointer for the 8-col chunks */
	cmpq	%r11, %rdi
	jae	.Lblock_rem		/* leftover columns (or done) */

	/* ---------- micro-kernel : 4 rows x 8 columns ---------- */
	leaq	(%r14,%r13), %r8	/* A row 1 */
	leaq	(%r8,%r13), %r9		/* A row 2 */
	leaq	(%r9,%r13), %r10	/* A row 3 */
	leaq	(%r12,%r12,2), %rdx	/* 3*row stride = row 3 of C */

	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	(%rdi,%r12), %ymm2
	vmovupd	32(%rdi,%r12), %ymm3
	vmovupd	(%rdi,%r12,2), %ymm4
	vmovupd	32(%rdi,%r12,2), %ymm5
	vmovupd	(%rdi,%rdx), %ymm6
	vmovupd	32(%rdi,%rdx), %ymm7

	vmulpd	%ymm13, %ymm0, %ymm0	/* C = beta * C  (once per element) */
	vmulpd	%ymm13, %ymm1, %ymm1
	vmulpd	%ymm13, %ymm2, %ymm2
	vmulpd	%ymm13, %ymm3, %ymm3
	vmulpd	%ymm13, %ymm4, %ymm4
	vmulpd	%ymm13, %ymm5, %ymm5
	vmulpd	%ymm13, %ymm6, %ymm6
	vmulpd	%ymm13, %ymm7, %ymm7

	movq	16(%rsp), %rcx		/* nk */
	movq	%rsi, %r11		/* B pointer for k = 0 */

.Lk48_k:
	vmulsd	(%rax), %xmm12, %xmm8	/* alpha * A[i+0][k] */
	vmulsd	(%r8),  %xmm12, %xmm9
	vmulsd	(%r9),  %xmm12, %xmm10
	vmulsd	(%r10), %xmm12, %xmm11
	vbroadcastsd %xmm8, %ymm8
	vbroadcastsd %xmm9, %ymm9
	vbroadcastsd %xmm10, %ymm10
	vbroadcastsd %xmm11, %ymm11

	vmovupd	(%r11), %ymm14		/* B[k][j..j+4) */
	vmulpd	%ymm14, %ymm8, %ymm15
	vaddpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm9, %ymm15
	vaddpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm10, %ymm15
	vaddpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm14, %ymm11, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6

	vmovupd	32(%r11), %ymm14	/* B[k][j+4..j+8) */
	vmulpd	%ymm14, %ymm8, %ymm15
	vaddpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm14, %ymm9, %ymm15
	vaddpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm14, %ymm10, %ymm15
	vaddpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm14, %ymm11, %ymm15
	vaddpd	%ymm15, %ymm7, %ymm7

	addq	$8, %rax
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	%r12, %r11
	decq	%rcx
	jnz	.Lk48_k

	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, (%rdi,%r12)
	vmovupd	%ymm3, 32(%rdi,%r12)
	vmovupd	%ymm4, (%rdi,%r12,2)
	vmovupd	%ymm5, 32(%rdi,%r12,2)
	vmovupd	%ymm6, (%rdi,%rdx)
	vmovupd	%ymm7, 32(%rdi,%rdx)

	addq	$64, %rdi
	addq	$64, %rsi
	jmp	.Lk48_chunk

	/*
	 * leftover columns (0..7) of the current 4-row block.
	 * On entry rdi = C pointer of the first unused column,
	 *          rsi = matching B pointer of row k = 0.
	 */
.Lblock_rem:
	movq	%rsi, %r10		/* B pointer of the column range */
	movq	%rdi, %r8		/* C pointer of the column range */
	movq	%r14, %rax		/* A row 0 of the block */
	leaq	(%r15,%r12), %r11	/* end of each C row */
	movq	$4, %rdi		/* 4 rows */
	movq	$0, 0(%rsp)		/* phase: continue the row block loop */
	jmp	.Lgen_row

/* ================= tail : last 1..3 rows, whole rows ================= */
.Ltail:
	testq	%rbx, %rbx
	jz	.Ldone
	movq	%rbx, %rdi		/* 1..3 rows */
	movq	%r15, %r8		/* C: first column */
	movq	%rbp, %r10		/* B: first column */
	movq	%r14, %rax		/* A row 0 */
	leaq	(%r15,%r12), %r11	/* end of each C row */
	movq	$1, 0(%rsp)		/* phase: all rows done */
	jmp	.Lgen_row

/*
 * Generic row driver : 1..4 rows, an arbitrary column range.
 *   rdi = number of rows
 *   r8  = C pointer of the first column of the range (row 0)
 *   r11 = C pointer of the end of the range           (row 0)
 *   r10 = B pointer of the first column of the range (row 0 of B)
 *   rax = A pointer of the first row
 * Advanced by one row (or one column chunk) by the driver itself.
 * The k loops use copies of the live pointers, so r8/r10/r11/rax/rdi stay valid.
 */
.Lgen_row:
	movq	%r10, %r9		/* B pointer for this row */

.Lgen8:					/* 8-column chunks */
	movq	%r11, %rdx
	subq	%r8, %rdx		/* bytes left in this row's range */
	cmpq	$64, %rdx
	jb	.Lgen4

	vmovupd	(%r8), %ymm0
	vmovupd	32(%r8), %ymm1
	vmulpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm13, %ymm1, %ymm1
	movq	16(%rsp), %rcx
	movq	%rax, %rdx
	movq	%r9, %rsi
.Lk18_k:
	vmulsd	(%rdx), %xmm12, %xmm2
	vbroadcastsd %xmm2, %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	$8, %rdx
	addq	%r12, %rsi
	decq	%rcx
	jnz	.Lk18_k
	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm1, 32(%r8)
	addq	$64, %r8
	addq	$64, %r9
	jmp	.Lgen8

.Lgen4:					/* 4-column chunk */
	cmpq	$32, %rdx
	jb	.Lgen2

	vmovupd	(%r8), %ymm0
	vmulpd	%ymm13, %ymm0, %ymm0
	movq	16(%rsp), %rcx
	movq	%rax, %rdx
	movq	%r9, %rsi
.Lk14_k:
	vmulsd	(%rdx), %xmm12, %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	$8, %rdx
	addq	%r12, %rsi
	decq	%rcx
	jnz	.Lk14_k
	vmovupd	%ymm0, (%r8)
	addq	$32, %r8
	addq	$32, %r9
	jmp	.Lgen8

.Lgen2:					/* 2-column chunk (128-bit) */
	cmpq	$16, %rdx
	jb	.Lgen1

	vmovupd	(%r8), %xmm0
	vmulpd	%xmm13, %xmm0, %xmm0
	movq	16(%rsp), %rcx
	movq	%rax, %rdx
	movq	%r9, %rsi
.Lk12_k:
	vmulsd	(%rdx), %xmm12, %xmm1
	vmovddup %xmm1, %xmm1
	vmovupd	(%rsi), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0
	addq	$8, %rdx
	addq	%r12, %rsi
	decq	%rcx
	jnz	.Lk12_k
	vmovupd	%xmm0, (%r8)
	addq	$16, %r8
	addq	$16, %r9
	jmp	.Lgen8

.Lgen1:					/* last column(s), scalar */
	cmpq	$8, %rdx
	jb	.Lgen_next_row

	vmovsd	(%r8), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	movq	16(%rsp), %rcx
	movq	%rax, %rdx
	movq	%r9, %rsi
.Lk11_k:
	vmulsd	(%rdx), %xmm12, %xmm1
	vmulsd	(%rsi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	%r12, %rsi
	decq	%rcx
	jnz	.Lk11_k
	vmovsd	%xmm0, (%r8)
	addq	$8, %r8
	addq	$8, %r9
	jmp	.Lgen8

.Lgen_next_row:
	addq	%r12, %r8
	addq	%r12, %r11
	addq	%r13, %rax
	decq	%rdi
	jnz	.Lgen_row

.Lgen_done:
	cmpq	$0, 0(%rsp)
	jne	.Ldone

.Lblock_next:
	leaq	(%r15,%r12,4), %r15	/* C += 4 rows */
	leaq	(%r14,%r13,4), %r14	/* A += 4 rows */
	subq	$4, %rbx
	jmp	.Lrows

/* ======================= epilogue ======================= */
.Ldone:
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
