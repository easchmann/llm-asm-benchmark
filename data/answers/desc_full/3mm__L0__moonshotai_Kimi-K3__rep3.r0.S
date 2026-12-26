	.text
	.globl	mm3
	.type	mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * SysV AMD64 argument registers:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 * Stack arguments (after push %rbp; mov %rsp,%rbp):
 *   [rbp+16] = A, [rbp+24] = B, [rbp+32] = F,
 *   [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
 *
 * Local frame slots:
 *   -48(%rbp)  = ni
 *   -56(%rbp)  = nj
 *   -64(%rbp)  = nk
 *   -72(%rbp)  = nl
 *   -80(%rbp)  = nm
 *   -88(%rbp)  = E
 *   -96(%rbp)  = A
 *   -104(%rbp) = B
 *   -112(%rbp) = F
 *   -120(%rbp) = C
 *   -128(%rbp) = D
 *   -136(%rbp) = G
 */

/*
 * MATMUL: computes X(m x n) = P(m x k) * Q(k x n), all row-major,
 * with separate multiply and add rounding (same semantics as the C code).
 *
 * Inputs:
 *   r13 = m, r9 = n, r14 = k, r15 = P, rbx = Q, r12 = X
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r10, r11, ymm0-ymm8.
 *
 * Register use inside:
 *   r10 = i, r11 = j, rax = kk
 *   rcx = &P[i*k] (row of P)
 *   rdx = &X[i*n] (row of X)
 *   r8  = n*8   (row stride of Q and X in bytes)
 *   rsi = walking pointer into P row
 *   rdi = walking pointer into Q (column block, advances by row stride)
 */
	.macro MATMUL
	xor	%r10d, %r10d			/* i = 0 */
.Lmm_i\@:
	cmp	%r13, %r10
	jge	.Lmm_done\@

	mov	%r10, %rax
	imul	%r14, %rax
	lea	(%r15,%rax,8), %rcx		/* rcx = P + i*k  (elements) */

	mov	%r10, %rax
	imul	%r9, %rax
	lea	(%r12,%rax,8), %rdx		/* rdx = X + i*n  (elements) */

	lea	(,%r9,8), %r8			/* r8 = n * 8 */

	xor	%r11d, %r11d			/* j = 0 */

	/* -------- vector loop, 16 columns per iteration -------- */
.Lmm_j16\@:
	lea	16(%r11), %rax
	cmp	%r9, %rax
	jg	.Lmm_j4\@			/* while j+16 <= n */

	vxorpd	%ymm0, %ymm0, %ymm0		/* accumulators */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	mov	%rcx, %rsi			/* ptrA = row of P */
	lea	(%rbx,%r11,8), %rdi		/* ptrB = Q + j */
	xor	%eax, %eax			/* kk = 0 */
.Lmm_k16\@:
	cmp	%r14, %rax
	jge	.Lmm_k16_done\@
	vbroadcastsd (%rsi), %ymm4		/* a = P[i][kk] */
	vmovupd	(%rdi), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	32(%rdi), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	64(%rdi), %ymm7
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmovupd	96(%rdi), %ymm8
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	add	$8, %rsi			/* next element of P row */
	add	%r8, %rdi			/* next row of Q */
	inc	%rax
	jmp	.Lmm_k16\@
.Lmm_k16_done\@:
	vmovupd	%ymm0, (%rdx,%r11,8)
	vmovupd	%ymm1, 32(%rdx,%r11,8)
	vmovupd	%ymm2, 64(%rdx,%r11,8)
	vmovupd	%ymm3, 96(%rdx,%r11,8)
	add	$16, %r11
	jmp	.Lmm_j16\@

	/* -------- vector loop, 4 columns per iteration -------- */
.Lmm_j4\@:
	lea	4(%r11), %rax
	cmp	%r9, %rax
	jg	.Lmm_j1\@			/* while j+4 <= n */

	vxorpd	%ymm0, %ymm0, %ymm0
	mov	%rcx, %rsi
	lea	(%rbx,%r11,8), %rdi
	xor	%eax, %eax
.Lmm_k4\@:
	cmp	%r14, %rax
	jge	.Lmm_k4_done\@
	vbroadcastsd (%rsi), %ymm1
	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$8, %rsi
	add	%r8, %rdi
	inc	%rax
	jmp	.Lmm_k4\@
.Lmm_k4_done\@:
	vmovupd	%ymm0, (%rdx,%r11,8)
	add	$4, %r11
	jmp	.Lmm_j4\@

	/* -------- scalar remainder, 1 column per iteration -------- */
.Lmm_j1\@:
	cmp	%r9, %r11
	jge	.Lmm_row_done\@			/* while j < n */

	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%rcx, %rsi
	lea	(%rbx,%r11,8), %rdi
	xor	%eax, %eax
.Lmm_k1\@:
	cmp	%r14, %rax
	jge	.Lmm_k1_done\@
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rsi
	add	%r8, %rdi
	inc	%rax
	jmp	.Lmm_k1\@
.Lmm_k1_done\@:
	vmovsd	%xmm0, (%rdx,%r11,8)
	inc	%r11
	jmp	.Lmm_j1\@

.Lmm_row_done\@:
	inc	%r10
	jmp	.Lmm_i\@
.Lmm_done\@:
	.endm

mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$96, %rsp

	/* Spill all arguments to the local frame */
	mov	%rdi, -48(%rbp)			/* ni */
	mov	%rsi, -56(%rbp)			/* nj */
	mov	%rdx, -64(%rbp)			/* nk */
	mov	%rcx, -72(%rbp)			/* nl */
	mov	%r8,  -80(%rbp)			/* nm */
	mov	%r9,  -88(%rbp)			/* E  */
	mov	16(%rbp), %rax
	mov	%rax, -96(%rbp)			/* A  */
	mov	24(%rbp), %rax
	mov	%rax, -104(%rbp)		/* B  */
	mov	32(%rbp), %rax
	mov	%rax, -112(%rbp)		/* F  */
	mov	40(%rbp), %rax
	mov	%rax, -120(%rbp)		/* C  */
	mov	48(%rbp), %rax
	mov	%rax, -128(%rbp)		/* D  */
	mov	56(%rbp), %rax
	mov	%rax, -136(%rbp)		/* G  */

	/* E(ni x nj) = A(ni x nk) * B(nk x nj) */
	mov	-48(%rbp), %r13			/* m = ni */
	mov	-56(%rbp), %r9			/* n = nj */
	mov	-64(%rbp), %r14			/* k = nk */
	mov	-96(%rbp), %r15			/* P = A */
	mov	-104(%rbp), %rbx		/* Q = B */
	mov	-88(%rbp), %r12			/* X = E */
	MATMUL

	/* F(nj x nl) = C(nj x nm) * D(nm x nl) */
	mov	-56(%rbp), %r13			/* m = nj */
	mov	-72(%rbp), %r9			/* n = nl */
	mov	-80(%rbp), %r14			/* k = nm */
	mov	-120(%rbp), %r15		/* P = C */
	mov	-128(%rbp), %rbx		/* Q = D */
	mov	-112(%rbp), %r12		/* X = F */
	MATMUL

	/* G(ni x nl) = E(ni x nj) * F(nj x nl) */
	mov	-48(%rbp), %r13			/* m = ni */
	mov	-72(%rbp), %r9			/* n = nl */
	mov	-56(%rbp), %r14			/* k = nj */
	mov	-88(%rbp), %r15			/* P = E */
	mov	-112(%rbp), %rbx		/* Q = F */
	mov	-136(%rbp), %r12		/* X = G */
	MATMUL

	vzeroupper
	add	$96, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
