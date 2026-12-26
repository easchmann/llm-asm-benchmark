	.text
	.globl	mm3
	.type	mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V registers on entry:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 *   stack: 8(%rsp)=A 16(%rsp)=B 24(%rsp)=F 32(%rsp)=C 40(%rsp)=D 48(%rsp)=G
 * After pushing rbx,rbp,r12-r15 (48 bytes), stack args move up by 48:
 *   56(%rsp)=A 64(%rsp)=B 72(%rsp)=F 80(%rsp)=C 88(%rsp)=D 96(%rsp)=G
 *
 * Per-product register usage:
 *   rbx = row index i
 *   rbp = inner index k
 *   rax = column index j
 *   r10 = q & -4  (vector part of a row)
 *   r11 = q & -4  spare...
 *   r12 = base pointer of Z
 *   r13 = pointer to row i of X (advances 8*q per row)
 *   r14 = pointer to Y[i][k] (advances 8 per k => 8*r per row, so no
 *         explicit per-row advance is needed)
 *   r15 = pointer to row k of Z (reset to r12 for every i, advances 8*q per k)
 *   ymm0 = broadcast of Y[i][k]; ymm1, ymm2 = temporaries
 */

/* PROD Xp, Yp, Zp, P, Q, R
 * X = Y * Z, where X is p x q, Y is p x r, Z is r x q
 * Xp/Yp/Zp : pointer operands of X, Y, Z (register or memory)
 * P, Q, R  : registers holding p, q, r (not modified)
 */
.macro PROD Xp, Yp, Zp, P, Q, R
	mov	\Q, %r10
	and	$-4, %r10		/* r10 = q & -4 */
	mov	\Zp, %r12		/* r12 = base of Z */
	mov	\Xp, %r13		/* r13 = base of X */
	mov	\Yp, %r14		/* r14 = base of Y */
	xor	%ebx, %ebx		/* i = 0 */
.Li\@:
	cmp	\P, %rbx		/* i < p ? */
	jae	.Ldone\@

	/* ---------- zero row i of X ---------- */
	vxorps	%ymm2, %ymm2, %ymm2
	xor	%eax, %eax		/* j = 0 */
.Lzv\@:
	cmp	%r10, %rax
	jae	.Lzs\@
	vmovups	%ymm2, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lzv\@
.Lzs\@:
	cmp	\Q, %rax		/* scalar tail: j < q ? */
	jae	.Lzdone\@
	vmovsd	%xmm2, (%r13,%rax,8)
	inc	%rax
	jmp	.Lzs\@
.Lzdone\@:

	/* ---------- k loop ---------- */
	mov	%r12, %r15		/* r15 = Z base for this row */
	xor	%ebp, %ebp		/* k = 0 */
.Lk\@:
	cmp	\R, %rbp		/* k < r ? */
	jae	.Lkdone\@
	vbroadcastsd (%r14), %ymm0	/* ymm0 = Y[i][k] */
	add	$8, %r14
	xor	%eax, %eax		/* j = 0 */
.Lv\@:
	cmp	%r10, %rax		/* vector part: j < q&-4 */
	jae	.Lvs\@
	vmovups	(%r13,%rax,8), %ymm1	/* X[i][j..j+3] */
	vmulpd	(%r15,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovups	%ymm1, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lv\@
.Lvs\@:
	cmp	\Q, %rax		/* scalar tail: j < q ? */
	jae	.Lvdone\@
	vmulsd	(%r15,%rax,8), %xmm0, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	inc	%rax
	jmp	.Lvs\@
.Lvdone\@:
	lea	(%r15,\Q,8), %r15	/* r15 += 8*q -> next row of Z */
	inc	%rbp
	jmp	.Lk\@
.Lkdone\@:
	lea	(%r13,\Q,8), %r13	/* r13 += 8*q -> next row of X */
	inc	%rbx
	jmp	.Li\@
.Ldone\@:
.endm

mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* E = A * B : p = ni (rdi), r = nk (rdx), q = nj (rsi) */
	PROD	%r9, 56(%rsp), 64(%rsp), %rdi, %rsi, %rdx

	/* F = C * D : p = nj (rsi), r = nm (r8), q = nl (rcx) */
	PROD	72(%rsp), 80(%rsp), 88(%rsp), %rsi, %rcx, %r8

	/* G = E * F : p = ni (rdi), r = nj (rsi), q = nl (rcx) */
	PROD	96(%rsp), %r9, 72(%rsp), %rdi, %rcx, %rsi

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm3, .-mm3
