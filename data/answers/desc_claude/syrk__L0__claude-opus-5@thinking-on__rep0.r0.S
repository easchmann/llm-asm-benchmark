/* syrk: C[i][j] = beta*C[i][j] + sum_k (alpha*A[i][k])*A[j][k]   (j <= i)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * The per-element accumulation order over k is kept identical to the
 * reference loop nest (k ascending, no FMA, no reassociation), so the
 * results are bit-identical to the scalar reference.
 *
 * Register map (main body):
 *   rbx = n*8      rcx = A base      rsi = m        r8  = n
 *   r9  = &C[i*n]  r10 = &A[i*m]     r11 = m*8      r12 = L = i+1
 *   r13 = j        r14 = &A[j*m]
 *   scratch: rax, rdx, rbp, rdi, r15
 *   ymm15 = alpha broadcast, ymm14 = beta broadcast
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lret

	vbroadcastsd	%xmm0, %ymm15		/* alpha */
	vbroadcastsd	%xmm1, %ymm14		/* beta  */

	movq	%rdi, %r8			/* n     */
	movq	%rdi, %rbx
	shlq	$3, %rbx			/* n*8   */
	movq	%rsi, %r11
	shlq	$3, %r11			/* m*8   */
	movq	%rdx, %r9			/* &C[0] */
	movq	%rcx, %r10			/* &A[0] */
	movq	$1, %r12			/* L = i+1 */

/* ======================= loop over rows i ========================= */
.Li_loop:

/* ---- C[i][0..i] *= beta ---- */
	xorq	%rax, %rax
	movq	%r12, %rdx
	andq	$-4, %rdx
	je	.Lscale_tail
.Lscale4:
	vmulpd	(%r9,%rax,8), %ymm14, %ymm0
	vmovupd	%ymm0, (%r9,%rax,8)
	addq	$4, %rax
	cmpq	%rdx, %rax
	jb	.Lscale4
.Lscale_tail:
	cmpq	%r12, %rax
	jae	.Lscale_done
	vmulsd	(%r9,%rax,8), %xmm14, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_tail
.Lscale_done:

	xorq	%r13, %r13			/* j = 0 */
	movq	%rcx, %r14			/* &A[j*m] */

/* ================= j-block of 8 columns =========================== */
.Lj8:
	leaq	8(%r13), %rax
	cmpq	%r12, %rax
	ja	.Lj4

	vmovupd	(%r9,%r13,8), %ymm0		/* C[i][j..j+3]   */
	vmovupd	32(%r9,%r13,8), %ymm1		/* C[i][j+4..j+7] */

	movq	%r14, %rdx			/* p0 = &A[j*m]       */
	leaq	(%r14,%r11,2), %rbp
	addq	%r11, %rbp			/* p1 = p0 + 3*m8     */
	leaq	(%rbp,%r11,2), %rdi
	addq	%r11, %rdi			/* p2 = p0 + 6*m8     */
	movq	%r10, %r15			/* pa = &A[i*m]       */
	movq	%rsi, %rax			/* remaining k        */

.Lk8_4:
	cmpq	$4, %rax
	jb	.Lk8_1

	/* ---- transpose 4x4 block of rows j..j+3 ---- */
	vmovupd	(%rdx), %ymm2
	vmovupd	(%rdx,%r11), %ymm3
	vmovupd	(%rdx,%r11,2), %ymm4
	vmovupd	(%rbp), %ymm5
	vunpcklpd %ymm3, %ymm2, %ymm6
	vunpckhpd %ymm3, %ymm2, %ymm7
	vunpcklpd %ymm5, %ymm4, %ymm2
	vunpckhpd %ymm5, %ymm4, %ymm3
	vperm2f128 $0x20, %ymm2, %ymm6, %ymm4	/* v0 = col k+0 */
	vperm2f128 $0x31, %ymm2, %ymm6, %ymm5	/* v2 = col k+2 */
	vperm2f128 $0x20, %ymm3, %ymm7, %ymm6	/* v1 = col k+1 */
	vperm2f128 $0x31, %ymm3, %ymm7, %ymm7	/* v3 = col k+3 */

	/* ---- transpose 4x4 block of rows j+4..j+7 ---- */
	vmovupd	(%rbp,%r11), %ymm8
	vmovupd	(%rbp,%r11,2), %ymm9
	vmovupd	(%rdi), %ymm10
	vmovupd	(%rdi,%r11), %ymm11
	vunpcklpd %ymm9, %ymm8, %ymm2
	vunpckhpd %ymm9, %ymm8, %ymm3
	vunpcklpd %ymm11, %ymm10, %ymm8
	vunpckhpd %ymm11, %ymm10, %ymm9
	vperm2f128 $0x20, %ymm8, %ymm2, %ymm10	/* w0 */
	vperm2f128 $0x31, %ymm8, %ymm2, %ymm11	/* w2 */
	vperm2f128 $0x20, %ymm9, %ymm3, %ymm2	/* w1 */
	vperm2f128 $0x31, %ymm9, %ymm3, %ymm3	/* w3 */

	/* k + 0 */
	vbroadcastsd (%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm4, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm10, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm1, %ymm1
	/* k + 1 */
	vbroadcastsd 8(%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm6, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm1, %ymm1
	/* k + 2 */
	vbroadcastsd 16(%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm5, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm11, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm1, %ymm1
	/* k + 3 */
	vbroadcastsd 24(%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm7, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm1, %ymm1

	addq	$32, %rdx
	addq	$32, %rbp
	addq	$32, %rdi
	addq	$32, %r15
	subq	$4, %rax
	jmp	.Lk8_4

.Lk8_1:
	testq	%rax, %rax
	jz	.Lk8_done
.Lk8_1loop:
	vmovsd	(%rdx), %xmm2
	vmovhpd	(%rdx,%r11), %xmm2, %xmm2
	vmovsd	(%rdx,%r11,2), %xmm3
	vmovhpd	(%rbp), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2
	vmovsd	(%rbp,%r11), %xmm4
	vmovhpd	(%rbp,%r11,2), %xmm4, %xmm4
	vmovsd	(%rdi), %xmm5
	vmovhpd	(%rdi,%r11), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm4, %ymm4
	vbroadcastsd (%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm2, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm12, %ymm13
	vaddpd	%ymm13, %ymm1, %ymm1
	addq	$8, %rdx
	addq	$8, %rbp
	addq	$8, %rdi
	addq	$8, %r15
	subq	$1, %rax
	jnz	.Lk8_1loop

.Lk8_done:
	vmovupd	%ymm0, (%r9,%r13,8)
	vmovupd	%ymm1, 32(%r9,%r13,8)
	addq	$8, %r13
	leaq	0(,%r11,8), %rax
	addq	%rax, %r14
	jmp	.Lj8

/* ================= j-block of 4 columns =========================== */
.Lj4:
	leaq	4(%r13), %rax
	cmpq	%r12, %rax
	ja	.Ljs

	vmovupd	(%r9,%r13,8), %ymm0		/* C[i][j..j+3] */

	movq	%r14, %rdx			/* p0 */
	leaq	(%r14,%r11,2), %rbp
	addq	%r11, %rbp			/* p1 = p0 + 3*m8 */
	movq	%r10, %r15			/* pa */
	movq	%rsi, %rax

.Lk4_4:
	cmpq	$4, %rax
	jb	.Lk4_1

	vmovupd	(%rdx), %ymm2
	vmovupd	(%rdx,%r11), %ymm3
	vmovupd	(%rdx,%r11,2), %ymm4
	vmovupd	(%rbp), %ymm5
	vunpcklpd %ymm3, %ymm2, %ymm6
	vunpckhpd %ymm3, %ymm2, %ymm7
	vunpcklpd %ymm5, %ymm4, %ymm2
	vunpckhpd %ymm5, %ymm4, %ymm3
	vperm2f128 $0x20, %ymm2, %ymm6, %ymm4	/* v0 */
	vperm2f128 $0x31, %ymm2, %ymm6, %ymm5	/* v2 */
	vperm2f128 $0x20, %ymm3, %ymm7, %ymm6	/* v1 */
	vperm2f128 $0x31, %ymm3, %ymm7, %ymm7	/* v3 */

	vbroadcastsd (%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm4, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0

	vbroadcastsd 8(%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm6, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0

	vbroadcastsd 16(%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm5, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0

	vbroadcastsd 24(%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm7, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0

	addq	$32, %rdx
	addq	$32, %rbp
	addq	$32, %r15
	subq	$4, %rax
	jmp	.Lk4_4

.Lk4_1:
	testq	%rax, %rax
	jz	.Lk4_done
.Lk4_1loop:
	vmovsd	(%rdx), %xmm2
	vmovhpd	(%rdx,%r11), %xmm2, %xmm2
	vmovsd	(%rdx,%r11,2), %xmm3
	vmovhpd	(%rbp), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2
	vbroadcastsd (%r15), %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12
	vmulpd	%ymm2, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0
	addq	$8, %rdx
	addq	$8, %rbp
	addq	$8, %r15
	subq	$1, %rax
	jnz	.Lk4_1loop

.Lk4_done:
	vmovupd	%ymm0, (%r9,%r13,8)
	addq	$4, %r13
	leaq	0(,%r11,4), %rax
	addq	%rax, %r14

/* ================= leftover single columns ======================== */
.Ljs:
	cmpq	%r12, %r13
	jae	.Lj_done

	vmovsd	(%r9,%r13,8), %xmm0
	movq	%r14, %rdx			/* &A[j*m] */
	movq	%r10, %r15			/* &A[i*m] */
	movq	%rsi, %rax
	testq	%rax, %rax
	jz	.Ljs_store
.Ljs_k:
	vmovsd	(%r15), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r15
	addq	$8, %rdx
	subq	$1, %rax
	jnz	.Ljs_k
.Ljs_store:
	vmovsd	%xmm0, (%r9,%r13,8)
	addq	$1, %r13
	addq	%r11, %r14
	jmp	.Ljs

.Lj_done:
	addq	%rbx, %r9			/* next C row */
	addq	%r11, %r10			/* next A row */
	addq	$1, %r12			/* L++        */
	cmpq	%r8, %r12
	jbe	.Li_loop

	vzeroupper
.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
