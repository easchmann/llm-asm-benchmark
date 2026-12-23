/*  mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *  E = A * B      (ni x nk) * (nk x nj) -> ni x nj
 *  F = C * D      (nj x nm) * (nm x nl) -> nj x nl
 *  G = E * F      (ni x nj) * (nj x nl) -> ni x nl
 *
 *  All row-major, 8-byte doubles.  E and F are scratch, G is written in full.
 *  System V AMD64 ABI, GNU as AT&T syntax, AVX/AVX2 only (no AVX-512).
 */

	.text
	.globl	mm3
	.type	mm3, @function

/*
 * zero_row ptr, cnt
 *   Zero cnt doubles starting at (ptr); ptr and cnt are clobbered.
 *   Width cascade: 16-wide, 4-wide, 2-wide, 1-wide.  Never touches memory
 *   outside the cnt elements.
 */
	.macro	zero_row ptr, cnt
	vxorpd	%ymm0, %ymm0, %ymm0
	cmp	$16, \cnt
	jl	2f
1:
	vmovupd	%ymm0, 0(\ptr)
	vmovupd	%ymm0, 32(\ptr)
	vmovupd	%ymm0, 64(\ptr)
	vmovupd	%ymm0, 96(\ptr)
	add	$128, \ptr
	sub	$16, \cnt
	cmp	$16, \cnt
	jge	1b
2:
	cmp	$4, \cnt
	jl	4f
3:
	vmovupd	%ymm0, 0(\ptr)
	add	$32, \ptr
	sub	$4, \cnt
	cmp	$4, \cnt
	jge	3b
4:
	cmp	$2, \cnt
	jl	5f
	vmovupd	%xmm0, 0(\ptr)
	add	$16, \ptr
	sub	$2, \cnt
5:
	test	\cnt, \cnt
	jle	6f
	vmovsd	%xmm0, 0(\ptr)
6:
	.endm

/*
 * acc_row src, dst, cnt
 *   For k in [0,cnt):  *(dst+k) += ymm0 * *(src+k)
 *   where ymm0 carries the same scalar in all 4 lanes (broadcast).
 *   src, dst and cnt are clobbered.  Never touches memory outside the
 *   cnt elements on either side.
 */
	.macro	acc_row src, dst, cnt
	cmp	$16, \cnt
	jl	2f
1:
	vmovupd	0(\src), %ymm1
	vmovupd	32(\src), %ymm2
	vmovupd	64(\src), %ymm3
	vmovupd	96(\src), %ymm4
	vmovupd	0(\dst), %ymm5
	vmovupd	32(\dst), %ymm6
	vmovupd	64(\dst), %ymm7
	vmovupd	96(\dst), %ymm8
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm1, 0(\dst)
	vmovupd	%ymm2, 32(\dst)
	vmovupd	%ymm3, 64(\dst)
	vmovupd	%ymm4, 96(\dst)
	add	$128, \src
	add	$128, \dst
	sub	$16, \cnt
	cmp	$16, \cnt
	jge	1b
2:
	cmp	$4, \cnt
	jl	4f
3:
	vmovupd	0(\src), %ymm1
	vmovupd	0(\dst), %ymm5
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 0(\dst)
	add	$32, \src
	add	$32, \dst
	sub	$4, \cnt
	cmp	$4, \cnt
	jge	3b
4:
	cmp	$2, \cnt
	jl	5f
	vmovupd	0(\src), %xmm1
	vmovupd	0(\dst), %xmm5
	vmulpd	%xmm0, %xmm1, %xmm1
	vaddpd	%xmm5, %xmm1, %xmm1
	vmovupd	%xmm1, 0(\dst)
	add	$16, \src
	add	$16, \dst
	sub	$2, \cnt
5:
	test	\cnt, \cnt
	jle	6f
	vmovsd	0(\src), %xmm1
	vmovsd	0(\dst), %xmm5
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	%xmm1, 0(\dst)
6:
	.endm


mm3:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp

	/* argument registers -> saved registers */
	mov	%rdi, %rbx		/* rbx = ni */
	mov	%rsi, %r12		/* r12 = nj */
	mov	%rdx, %r13		/* r13 = nk */
	mov	%rcx, %r14		/* r14 = nl */
	mov	%r8,  %r15		/* r15 = nm */
	mov	%r9,  %rbp		/* rbp = E  */

	/* stack arguments after the 6 pushes (48 bytes):
	   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
	   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)                       */

	/* ============================================================
	 * Pass I :  E = A * B        i in [0,ni), k in [0,nk), j in [0,nj)
	 * ============================================================ */
	xor	%esi, %esi			/* i   = 0 */
	mov	56(%rsp), %rax			/* rax = A row pointer */
	mov	%rbp, %rdx			/* rdx = E row pointer */
.L_i1:
	mov	%rdx, %r11
	mov	%r12, %r8
	zero_row %r11, %r8			/* zero E(i, *) */

	xor	%edi, %edi			/* k   = 0 */
	mov	64(%rsp), %rcx			/* rcx = B row pointer */
	mov	%rax, %r9			/* r9  = &A(i,k) */
.L_k1:
	vbroadcastsd (%r9), %ymm0		/* broadcast A(i,k) */
	mov	%rcx, %r10			/* src = B(k, *) */
	mov	%rdx, %r11			/* dst = E(i, *) */
	mov	%r12, %r8			/* len = nj */
	acc_row %r10, %r11, %r8

	add	$8, %r9
	lea	(%rcx, %r12, 8), %rcx		/* next B row */
	inc	%rdi
	cmp	%r13, %rdi
	jl	.L_k1

	lea	(%rdx, %r12, 8), %rdx		/* next E row */
	lea	(%rax, %r13, 8), %rax		/* next A row */
	inc	%rsi
	cmp	%rbx, %rsi
	jl	.L_i1


	/* ============================================================
	 * Pass II :  F = C * D       j in [0,nj), m in [0,nm), l in [0,nl)
	 * ============================================================ */
	xor	%esi, %esi			/* j   = 0 */
	mov	80(%rsp), %rax			/* rax = C row pointer */
	mov	72(%rsp), %rdx			/* rdx = F row pointer */
.L_j2:
	mov	%rdx, %r11
	mov	%r14, %r8
	zero_row %r11, %r8			/* zero F(j, *) */

	xor	%edi, %edi			/* m   = 0 */
	mov	88(%rsp), %rcx			/* rcx = D row pointer */
	mov	%rax, %r9			/* r9  = &C(j,m) */
.L_m2:
	vbroadcastsd (%r9), %ymm0		/* broadcast C(j,m) */
	mov	%rcx, %r10			/* src = D(m, *) */
	mov	%rdx, %r11			/* dst = F(j, *) */
	mov	%r14, %r8			/* len = nl */
	acc_row %r10, %r11, %r8

	add	$8, %r9
	lea	(%rcx, %r14, 8), %rcx		/* next D row */
	inc	%rdi
	cmp	%r15, %rdi
	jl	.L_m2

	lea	(%rdx, %r14, 8), %rdx		/* next F row */
	lea	(%rax, %r15, 8), %rax		/* next C row */
	inc	%rsi
	cmp	%r12, %rsi
	jl	.L_j2


	/* ============================================================
	 * Pass III :  G = E * F      i in [0,ni), j in [0,nj), l in [0,nl)
	 * ============================================================ */
	xor	%esi, %esi			/* i   = 0 */
	mov	%rbp, %rax			/* rax = E row pointer */
	mov	96(%rsp), %rdx			/* rdx = G row pointer */
.L_i3:
	mov	%rdx, %r11
	mov	%r14, %r8
	zero_row %r11, %r8			/* zero G(i, *) (undefined input) */

	xor	%edi, %edi			/* j   = 0 */
	mov	72(%rsp), %rcx			/* rcx = F row pointer */
	mov	%rax, %r9			/* r9  = &E(i,j) */
.L_j3:
	vbroadcastsd (%r9), %ymm0		/* broadcast E(i,j) */
	mov	%rcx, %r10			/* src = F(j, *) */
	mov	%rdx, %r11			/* dst = G(i, *) */
	mov	%r14, %r8			/* len = nl */
	acc_row %r10, %r11, %r8

	add	$8, %r9
	lea	(%rcx, %r14, 8), %rcx		/* next F row */
	inc	%rdi
	cmp	%r12, %rdi
	jl	.L_j3

	lea	(%rdx, %r14, 8), %rdx		/* next G row */
	lea	(%rax, %r12, 8), %rax		/* next E row */
	inc	%rsi
	cmp	%rbx, %rsi
	jl	.L_i3


	/* epilogue */
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
