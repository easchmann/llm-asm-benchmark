/*  syrk:  C = alpha * A * A' + beta * C  (lower triangle of C, incl. diagonal)
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C : n x n row-major      A : n x m row-major     (C and A must not overlap)
 * Only elements C[i][j] with j <= i are touched.
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	/* ---- bit strides -------------------------------------------- */
	lea	r8,  [rdi*8 + 8]	/* r8  = 8*(n+1) : &C[i][i] -> &C[i+1][i+1] */
	lea	r9,  [rsi*8]		/* r9  = 8*m     : A row stride = dot length */
	imul	r10, r9, rdi		/* r10 = 8*m*n                            */
	add	r10, rcx		/* r10 = A end (one past A[n-1][m-1])      */

	vmovapd	xmm14, xmm0		/* alpha */
	vmovapd	xmm15, xmm1		/* beta  */

	/* Registers:
	 *   rcx  = &A[0][0]  (constant, j-loop sentinel)
	 *   r10  = A end      (i-loop sentinel)
	 *   r13  = &A[i][0]   r14 = &A[j][0]   r15 = &C[i][j]
	 *   rdx  = &C[i][i]   (diagonal cursor, += r8 per i)
	 *   r14  walks down the A rows, r15 walks down the C row.
	 * All arithmetic is 64-bit; no callee-saved registers are used.
	 */

	mov	r13, rcx		/* r13 = &A[0][0] */

.L_i:					/* for i = 0 .. n-1 */
	cmp	r13, r10
	jae	.L_done

	mov	r14, r13		/* j = i : &A[j][0] = &A[i][0] */
	mov	r15, rdx		/* j = i : &C[i][j] = &C[i][i] */

.L_j:					/* for j = i down to 0 */

	/* ---- clear accumulators ----------------------------------- */
	vxorps	ymm0, ymm0, ymm0
	vxorps	ymm1, ymm1, ymm1
	vxorps	ymm2, ymm2, ymm2
	vxorps	ymm3, ymm3, ymm3
	vxorps	xmm7, xmm7, xmm7	/* 2-wide tail accumulator */
	vxorps	xmm8, xmm8, xmm8	/* 1-wide tail accumulator */

	xor	eax, eax		/* rax = byte offset k*8 */

	/* ---- phase (a): 16 doubles per iteration, 4 accumulators --- */
.L_k16_chk:
	lea	r11, [rax + 128]
	cmp	r11, r9			/* rax + 128 <= 8*m ? */
	ja	.L_k4_chk
.L_k16:
	vmovupd	ymm4, [r13 + rax]
	vmovupd	ymm5, [r14 + rax]
	vmulpd	ymm6, ymm4, ymm5
	vaddpd	ymm0, ymm0, ymm6

	vmovupd	ymm4, [r13 + rax + 32]
	vmovupd	ymm5, [r14 + rax + 32]
	vmulpd	ymm6, ymm4, ymm5
	vaddpd	ymm1, ymm1, ymm6

	vmovupd	ymm4, [r13 + rax + 64]
	vmovupd	ymm5, [r14 + rax + 64]
	vmulpd	ymm6, ymm4, ymm5
	vaddpd	ymm2, ymm2, ymm6

	vmovupd	ymm4, [r13 + rax + 96]
	vmovupd	ymm5, [r14 + rax + 96]
	vmulpd	ymm6, ymm4, ymm5
	vaddpd	ymm3, ymm3, ymm6

	mov	rax, r11
	lea	r11, [rax + 128]
	cmp	r11, r9
	jbe	.L_k16

	/* ---- phase (b): 4 doubles per iteration -------------------- */
.L_k4_chk:
	lea	r11, [rax + 32]
	cmp	r11, r9			/* rax + 32 <= 8*m ? */
	ja	.L_k2
.L_k4:
	vmovupd	ymm4, [r13 + rax]
	vmovupd	ymm5, [r14 + rax]
	vmulpd	ymm6, ymm4, ymm5
	vaddpd	ymm0, ymm0, ymm6

	mov	rax, r11
	lea	r11, [rax + 32]
	cmp	r11, r9
	jbe	.L_k4

	/* ---- phase (c): 2-wide tail, at most once ------------------ */
.L_k2:
	lea	r11, [rax + 16]
	cmp	r11, r9			/* rax + 16 <= 8*m ? */
	ja	.L_k1
	vmovupd	xmm4, [r13 + rax]
	vmovupd	xmm5, [r14 + rax]
	vmulpd	xmm6, xmm4, xmm5
	vaddpd	xmm7, xmm7, xmm6
	mov	rax, r11

	/* ---- phase (d): 1-wide tail, at most once ------------------ */
.L_k1:
	lea	r11, [rax + 8]
	cmp	r11, r9			/* rax + 8 <= 8*m ? */
	ja	.L_red
	vmovsd	xmm4, [r13 + rax]
	vmovsd	xmm5, [r14 + rax]
	vmulsd	xmm6, xmm4, xmm5
	vaddsd	xmm8, xmm8, xmm6

	/* ---- reduce 16 + 2 + 1 partial sums to s ------------------- */
.L_red:
	vaddpd	ymm0, ymm0, ymm1
	vaddpd	ymm2, ymm2, ymm3
	vaddpd	ymm0, ymm0, ymm2	/* ymm0 = 4 partial sums */

	vextractf128 xmm6, ymm0, 1
	vaddpd	xmm6, xmm6, xmm0	/* 2 partial sums */
	vaddpd	xmm6, xmm6, xmm7	/* + 2-wide tail   */

	vpermilpd xmm4, xmm6, 1		/* swap the two lanes */
	vaddsd	xmm6, xmm6, xmm4	/* s = full scalar sum */
	vaddsd	xmm6, xmm6, xmm8	/* + 1-wide tail       */

	/* ---- C[i][j] = alpha*s + beta*C[i][j] ---------------------- */
	vmovsd	xmm9, [r15]		/* old C[i][j]      */
	vmulsd	xmm9, xmm9, xmm15	/* beta  * C[i][j]  */
	vmulsd	xmm10, xmm6, xmm14	/* alpha * s        */
	vaddsd	xmm9, xmm9, xmm10
	vmovsd	[r15], xmm9

	/* ---- next j ------------------------------------------------ */
	sub	r15, 8			/* &C[i][j-1]  */
	sub	r14, r9			/* &A[j-1][0]  */
	cmp	r14, rcx		/* j >= 0 ?    */
	jae	.L_j

	/* ---- next i ------------------------------------------------ */
	add	rdx, r8			/* &C[i+1][i+1] */
	add	r13, r9			/* &A[i+1][0]   */
	jmp	.L_i

.L_done:
	vzeroupper
	ret

	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
