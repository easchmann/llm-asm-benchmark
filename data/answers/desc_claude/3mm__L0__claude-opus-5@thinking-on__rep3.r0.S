/* mm3: triple matrix multiplication
 *   E = A * B   (ni x nj = ni x nk * nk x nj)
 *   F = C * D   (nj x nl = nj x nm * nm x nl)
 *   G = E * F   (ni x nl = ni x nj * nj x nl)
 *
 * All matrices row-major, doubles.
 * SysV x86-64, AVX (no FMA, no AVX-512).
 */

	.text

/*----------------------------------------------------------------------
 * MMKERNEL : Out[M x N] = L[M x K] * R[K x N]
 *
 * register contract on entry:
 *   %rax = M   (number of output rows, >= 0)
 *   %rbx = N   (number of output cols, >= 1)
 *   %r12 = K   (inner dimension, >= 1)
 *   %r13 = L   (pointer, M x K)
 *   %r14 = R   (pointer, K x N)
 *   %r15 = Out (pointer, M x N)
 *
 * clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r13, r15,
 *           ymm0-ymm5
 *
 * Algorithm: row-wise "axpy" form.  For each output row i:
 *   pass k=0 stores  Out[j] = L[i][0]*R[0][j]
 *   then k is consumed two at a time:
 *                    Out[j] += L[i][k]*R[k][j] + L[i][k+1]*R[k+1][j]
 *   with the j loop unrolled 8 doubles (2 ymm) wide plus 4-wide and
 *   scalar tails.
 *----------------------------------------------------------------------*/
.macro MMKERNEL
	test	%rax, %rax
	jle	99f
	mov	%rbx, %r8
	shl	$3, %r8			/* row stride of R/Out in bytes */

10:	/* ---------------- one output row ---------------- */
	/* k = 0 : initialize the output row (no load of Out needed) */
	vbroadcastsd (%r13), %ymm0
	mov	%r14, %r9		/* R row 0 */
	mov	%r15, %r10		/* Out row */
	mov	%rbx, %rcx		/* j counter */
11:	cmp	$8, %rcx
	jb	12f
	vmulpd	(%r9), %ymm0, %ymm1
	vmulpd	32(%r9), %ymm0, %ymm2
	vmovupd	%ymm1, (%r10)
	vmovupd	%ymm2, 32(%r10)
	add	$64, %r9
	add	$64, %r10
	sub	$8, %rcx
	jmp	11b
12:	cmp	$4, %rcx
	jb	13f
	vmulpd	(%r9), %ymm0, %ymm1
	vmovupd	%ymm1, (%r10)
	add	$32, %r9
	add	$32, %r10
	sub	$4, %rcx
13:	test	%rcx, %rcx
	jz	20f
14:	vmulsd	(%r9), %xmm0, %xmm1
	vmovsd	%xmm1, (%r10)
	add	$8, %r9
	add	$8, %r10
	dec	%rcx
	jnz	14b

20:	/* k = 1 .. K-1 */
	mov	$1, %rdx		/* current k */
	lea	(%r14,%r8,1), %r11	/* &R[k][0] */
21:	mov	%r12, %rsi
	sub	%rdx, %rsi		/* remaining k's */
	jle	40f
	cmp	$2, %rsi
	jb	30f

	/* ---- two k values at once ---- */
	vbroadcastsd (%r13,%rdx,8), %ymm0
	vbroadcastsd 8(%r13,%rdx,8), %ymm3
	mov	%r11, %r9		/* R[k]   */
	lea	(%r11,%r8,1), %rdi	/* R[k+1] */
	mov	%r15, %r10
	mov	%rbx, %rcx
22:	cmp	$8, %rcx
	jb	23f
	vmulpd	(%r9), %ymm0, %ymm1
	vmulpd	32(%r9), %ymm0, %ymm2
	vmulpd	(%rdi), %ymm3, %ymm4
	vmulpd	32(%rdi), %ymm3, %ymm5
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm2, %ymm2
	vaddpd	(%r10), %ymm1, %ymm1
	vaddpd	32(%r10), %ymm2, %ymm2
	vmovupd	%ymm1, (%r10)
	vmovupd	%ymm2, 32(%r10)
	add	$64, %r9
	add	$64, %rdi
	add	$64, %r10
	sub	$8, %rcx
	jmp	22b
23:	cmp	$4, %rcx
	jb	24f
	vmulpd	(%r9), %ymm0, %ymm1
	vmulpd	(%rdi), %ymm3, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	(%r10), %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	add	$32, %r9
	add	$32, %rdi
	add	$32, %r10
	sub	$4, %rcx
24:	test	%rcx, %rcx
	jz	26f
25:	vmulsd	(%r9), %xmm0, %xmm1
	vmulsd	(%rdi), %xmm3, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vaddsd	(%r10), %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)
	add	$8, %r9
	add	$8, %rdi
	add	$8, %r10
	dec	%rcx
	jnz	25b
26:	lea	(%r11,%r8,2), %r11	/* advance two R rows */
	add	$2, %rdx
	jmp	21b

30:	/* ---- last single k ---- */
	vbroadcastsd (%r13,%rdx,8), %ymm0
	mov	%r11, %r9
	mov	%r15, %r10
	mov	%rbx, %rcx
31:	cmp	$8, %rcx
	jb	32f
	vmulpd	(%r9), %ymm0, %ymm1
	vmulpd	32(%r9), %ymm0, %ymm2
	vaddpd	(%r10), %ymm1, %ymm1
	vaddpd	32(%r10), %ymm2, %ymm2
	vmovupd	%ymm1, (%r10)
	vmovupd	%ymm2, 32(%r10)
	add	$64, %r9
	add	$64, %r10
	sub	$8, %rcx
	jmp	31b
32:	cmp	$4, %rcx
	jb	33f
	vmulpd	(%r9), %ymm0, %ymm1
	vaddpd	(%r10), %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	add	$32, %r9
	add	$32, %r10
	sub	$4, %rcx
33:	test	%rcx, %rcx
	jz	40f
34:	vmulsd	(%r9), %xmm0, %xmm1
	vaddsd	(%r10), %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)
	add	$8, %r9
	add	$8, %r10
	dec	%rcx
	jnz	34b

40:	/* next output row */
	lea	(%r13,%r12,8), %r13	/* L += K  */
	add	%r8, %r15		/* Out += N */
	dec	%rax
	jnz	10b
99:
.endm

/*----------------------------------------------------------------------
 * void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
 *          const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G)
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * stack (at entry): 8=A 16=B 24=F 32=C 40=D 48=G
 *----------------------------------------------------------------------*/
	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp		/* total 112 bytes below entry rsp */

	/* spill the scalar arguments we need later */
	mov	%rdi, 0(%rsp)		/* ni */
	mov	%rsi, 8(%rsp)		/* nj */
	mov	%rdx, 16(%rsp)		/* nk */
	mov	%rcx, 24(%rsp)		/* nl */
	mov	%r8,  32(%rsp)		/* nm */
	mov	%r9,  40(%rsp)		/* E  */

	/* ---- E[ni x nj] = A[ni x nk] * B[nk x nj] ---- */
	mov	0(%rsp),   %rax		/* M = ni */
	mov	8(%rsp),   %rbx		/* N = nj */
	mov	16(%rsp),  %r12		/* K = nk */
	mov	120(%rsp), %r13		/* L = A  */
	mov	128(%rsp), %r14		/* R = B  */
	mov	%r9, %r15		/* Out = E */
	MMKERNEL

	/* ---- F[nj x nl] = C[nj x nm] * D[nm x nl] ---- */
	mov	8(%rsp),   %rax		/* M = nj */
	mov	24(%rsp),  %rbx		/* N = nl */
	mov	32(%rsp),  %r12		/* K = nm */
	mov	144(%rsp), %r13		/* L = C  */
	mov	152(%rsp), %r14		/* R = D  */
	mov	136(%rsp), %r15		/* Out = F */
	MMKERNEL

	/* ---- G[ni x nl] = E[ni x nj] * F[nj x nl] ---- */
	mov	0(%rsp),   %rax		/* M = ni */
	mov	24(%rsp),  %rbx		/* N = nl */
	mov	8(%rsp),   %r12		/* K = nj */
	mov	40(%rsp),  %r13		/* L = E  */
	mov	136(%rsp), %r14		/* R = F  */
	mov	160(%rsp), %r15		/* Out = G */
	MMKERNEL

	vzeroupper
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
