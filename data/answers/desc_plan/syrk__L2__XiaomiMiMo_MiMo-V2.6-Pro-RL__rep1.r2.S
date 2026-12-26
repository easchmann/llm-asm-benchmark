/*  syrk:  C = alpha * A * A' + beta * C   (lower triangle of C, incl. diagonal)
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
 *
 * C : n x n row-major        A : n x m row-major     (C and A must not overlap)
 * Only elements C[i][j] with j <= i are written; above-diagonal entries are
 * never read or written.
 *
 * The only registers modified are caller-saved ones and the three
 * callee-saved registers %r13/%r14/%r15, which are saved on the stack in the
 * prologue and restored in the epilogue.  No calls are made.
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	/* ---- prologue: preserve callee-saved registers ------- */
	push	%r13
	push	%r14
	push	%r15

	/* ---- strides / sentinels ------------------------------- */
	mov	%rdi, %r8
	shl	$3, %r8			/* r8  = 8*n               */
	add	$8, %r8			/* r8  = 8*(n+1) : &C[i][i] -> &C[i+1][i+1] */

	mov	%rsi, %r9
	shl	$3, %r9			/* r9  = 8*m : A row stride = dot length (bytes) */

	mov	%rdi, %r10
	imul	%r9, %r10		/* r10 = 8*m*n                */
	add	%rcx, %r10		/* r10 = one past the end of A */

	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta  */

	/* Registers:
	 *   %rcx = &A[0][0]   (constant, j-loop sentinel)
	 *   %r10 = A end      (i-loop sentinel)
	 *   %r13 = &A[i][0]   %r14 = &A[j][0]   %r15 = &C[i][j]
	 *   %rdx = &C[i][i]   (diagonal cursor, += r8 per i)
	 */
	mov	%rcx, %r13		/* r13 = &A[0][0] */

.L_i:					/* for i = 0 .. n-1 */
	cmp	%r10, %r13
	jae	.L_done

	mov	%r13, %r14		/* j = i : &A[j][0] = &A[i][0] */
	mov	%rdx, %r15		/* j = i : &C[i][j] = &C[i][i] */

.L_j:					/* for j = i down to 0 */

	/* ---- clear accumulators ------------------------------- */
	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3
	vxorps	%xmm7, %xmm7, %xmm7	/* 2-wide tail accumulator */
	vxorps	%xmm8, %xmm8, %xmm8	/* 1-wide tail accumulator */

	xor	%eax, %eax		/* byte offset within the rows */

	/* ---- phase (a): 16 doubles per iteration --------------- */
.L_k16_chk:
	lea	128(%rax), %r11
	cmp	%r9, %r11		/* rax + 128 <= 8*m ? */
	ja	.L_k4_chk
.L_k16:
	vmovupd	(%r13,%rax), %ymm4
	vmovupd	(%r14,%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0

	vmovupd	32(%r13,%rax), %ymm4
	vmovupd	32(%r14,%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1

	vmovupd	64(%r13,%rax), %ymm4
	vmovupd	64(%r14,%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%r13,%rax), %ymm4
	vmovupd	96(%r14,%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	mov	%r11, %rax
	lea	128(%rax), %r11
	cmp	%r9, %r11
	jbe	.L_k16

	/* ---- phase (b): 4 doubles per iteration ---------------- */
.L_k4_chk:
	lea	32(%rax), %r11
	cmp	%r9, %r11		/* rax + 32 <= 8*m ? */
	ja	.L_k2
.L_k4:
	vmovupd	(%r13,%rax), %ymm4
	vmovupd	(%r14,%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0

	mov	%r11, %rax
	lea	32(%rax), %r11
	cmp	%r9, %r11
	jbe	.L_k4

	/* ---- phase (c): 2-wide tail, at most once -------------- */
.L_k2:
	lea	16(%rax), %r11
	cmp	%r9, %r11		/* rax + 16 <= 8*m ? */
	ja	.L_k1
	vmovupd	(%r13,%rax), %xmm4
	vmovupd	(%r14,%rax), %xmm5
	vmulpd	%xmm5, %xmm4, %xmm6
	vaddpd	%xmm6, %xmm7, %xmm7
	mov	%r11, %rax

	/* ---- phase (d): 1-wide tail, at most once -------------- */
.L_k1:
	lea	8(%rax), %r11
	cmp	%r9, %r11		/* rax + 8 <= 8*m ? */
	ja	.L_red
	vmovsd	(%r13,%rax), %xmm4
	vmovsd	(%r14,%rax), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm8, %xmm8

	/* ---- reduce partial sums to a scalar s ----------------- */
.L_red:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* ymm0: four lane sums */

	vextractf128 $1, %ymm0, %xmm6
	vaddpd	%xmm0, %xmm6, %xmm6	/* two lane sums         */
	vaddpd	%xmm7, %xmm6, %xmm6	/* + 2-wide tail         */

	vpermilpd $1, %xmm6, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm6	/* s (so far)            */
	vaddsd	%xmm8, %xmm6, %xmm6	/* + 1-wide tail         */

	/* ---- C[i][j] = alpha*s + beta*C[i][j] ------------------ */
	vmovsd	(%r15), %xmm9		/* old C[i][j]          */
	vmulsd	%xmm15, %xmm9, %xmm9	/* beta  * C[i][j]      */
	vmulsd	%xmm14, %xmm6, %xmm10	/* alpha * s            */
	vaddsd	%xmm10, %xmm9, %xmm9
	vmovsd	%xmm9, (%r15)

	/* ---- next j -------------------------------------------- */
	sub	$8, %r15		/* &C[i][j-1] */
	sub	%r9, %r14		/* &A[j-1][0] */
	cmp	%rcx, %r14		/* j >= 0 ?   */
	jae	.L_j

	/* ---- next i -------------------------------------------- */
	add	%r8, %rdx		/* &C[i+1][i+1] */
	add	%r9, %r13		/* &A[i+1][0]   */
	jmp	.L_i

.L_done:
	vzeroupper

	/* ---- epilogue: restore callee-saved registers --------- */
	pop	%r15
	pop	%r14
	pop	%r13
	ret

	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
