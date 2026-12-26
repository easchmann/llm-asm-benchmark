/*
 * mm3.S
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 * All matrices are row-major.  Computes
 *      E = A * B   (ni x nk) * (nk x nj)  ->  ni x nj
 *      F = C * D   (nj x nm) * (nm x nl)  ->  nj x nl
 *      G = E * F   (ni x nj) * (nj x nl)  ->  ni x nl
 *
 * Implementation: a single AVX2 kernel that computes
 *      Z(p x r) = X(p x q) * Y(q x r)
 * with the inner loop blocked over 32 columns of Z and q as the
 * reduction loop.  Accumulators live in ymm registers, so each
 * element of X is broadcast once per column block and each row of Y
 * is streamed once per output row.
 *
 * No external function is ever called.
 */

	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$144, %rsp		/* 3 task descriptors * 6 qwords */

	/*
	 * Incoming register arguments:
	 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	 * Incoming stack arguments (8(%rsp) at entry ...):
	 *   A, B, F, C, D, G
	 * After the 6 pushes and the 144 byte local area they are at
	 *   200(%rsp) = A, 208 = B, 216 = F, 224 = C, 232 = D, 240 = G
	 *
	 * Task descriptor: p, q, r, X, Y, Z   for
	 *   Z(p x r) = X(p x q) * Y(q x r)      (Z row stride = r)
	 */

	/* ------- task 0:  E = A * B ------- */
	movq	%rdi,   0(%rsp)		/* p = ni */
	movq	%rdx,   8(%rsp)		/* q = nk */
	movq	%rsi,  16(%rsp)		/* r = nj */
	movq	200(%rsp), %rax
	movq	%rax,  24(%rsp)		/* X = A */
	movq	208(%rsp), %rax
	movq	%rax,  32(%rsp)		/* Y = B */
	movq	%r9,   40(%rsp)		/* Z = E */

	/* ------- task 1:  F = C * D ------- */
	movq	%rsi,  48(%rsp)		/* p = nj */
	movq	%r8,   56(%rsp)		/* q = nm */
	movq	%rcx,  64(%rsp)		/* r = nl */
	movq	224(%rsp), %rax
	movq	%rax,  72(%rsp)		/* X = C */
	movq	232(%rsp), %rax
	movq	%rax,  80(%rsp)		/* Y = D */
	movq	216(%rsp), %rax
	movq	%rax,  88(%rsp)		/* Z = F */

	/* ------- task 2:  G = E * F ------- */
	movq	%rdi,  96(%rsp)		/* p = ni */
	movq	%rsi, 104(%rsp)		/* q = nj */
	movq	%rcx, 112(%rsp)		/* r = nl */
	movq	%r9,  120(%rsp)		/* X = E */
	movq	216(%rsp), %rax
	movq	%rax, 128(%rsp)		/* Y = F */
	movq	240(%rsp), %rax
	movq	%rax, 136(%rsp)		/* Z = G */

	leaq	(%rsp), %r11		/* r11 -> current task descriptor */
					/* (r11 is never touched by kernel) */

	.p2align 4
.Ltask:
	movq	  0(%r11), %rbx		/* p  : rows of Z           */
	movq	  8(%r11), %rbp		/* q  : inner dimension     */
	movq	 16(%r11), %r12		/* r  : cols of Z (stride)  */
	movq	 24(%r11), %r13		/* X  : p x q               */
	movq	 32(%r11), %r14		/* Y  : q x r               */
	movq	 40(%r11), %r15		/* Z  : p x r               */
	addq	$48, %r11

	/*
	 * Z = X * Y
	 *   rdi = pointer to current row of Z
	 *   r10 = pointer to current row of X
	 *   rax = row index
	 *   rdx = jb (first column of the current 32-wide block)
	 */
	xorl	%eax, %eax
	movq	%r15, %rdi
	movq	%r13, %r10

	.p2align 4
.Lrow:
	cmpq	%rbx, %rax
	jge	.Ltask_end

	xorl	%edx, %edx		/* jb = 0 */

	.p2align 4
.Lblock:
	movq	%rdx, %r8
	addq	$32, %r8
	cmpq	%r12, %r8
	jg	.Ltail			/* less than 32 columns left */

	/* ymm1..ymm8 = 8 accumulators, 4 doubles each */
	vpxor	%ymm1, %ymm1, %ymm1
	vmovapd	%ymm1, %ymm2
	vmovapd	%ymm1, %ymm3
	vmovapd	%ymm1, %ymm4
	vmovapd	%ymm1, %ymm5
	vmovapd	%ymm1, %ymm6
	vmovapd	%ymm1, %ymm7
	vmovapd	%ymm1, %ymm8

	xorl	%ecx, %ecx		/* k = 0 */
	movq	%r14, %rsi		/* pointer to row k of Y */

	.p2align 4
.Lk:
	cmpq	%rbp, %rcx
	jge	.Lstore

	vbroadcastsd (%r10,%rcx,8), %ymm0	/* x = X[i][k] */

	/* columns jb .. jb+15 */
	vmovupd	  0(%rsi,%rdx,8), %ymm9
	vmovupd	 32(%rsi,%rdx,8), %ymm10
	vmovupd	 64(%rsi,%rdx,8), %ymm11
	vmovupd	 96(%rsi,%rdx,8), %ymm12
	vmulpd	%ymm0, %ymm9,  %ymm9
	vmulpd	%ymm0, %ymm10, %ymm10
	vmulpd	%ymm0, %ymm11, %ymm11
	vmulpd	%ymm0, %ymm12, %ymm12
	vaddpd	%ymm9,  %ymm1, %ymm1
	vaddpd	%ymm10, %ymm2, %ymm2
	vaddpd	%ymm11, %ymm3, %ymm3
	vaddpd	%ymm12, %ymm4, %ymm4

	/* columns jb+16 .. jb+31 */
	vmovupd	128(%rsi,%rdx,8), %ymm9
	vmovupd	160(%rsi,%rdx,8), %ymm10
	vmovupd	192(%rsi,%rdx,8), %ymm11
	vmovupd	224(%rsi,%rdx,8), %ymm12
	vmulpd	%ymm0, %ymm9,  %ymm9
	vmulpd	%ymm0, %ymm10, %ymm10
	vmulpd	%ymm0, %ymm11, %ymm11
	vmulpd	%ymm0, %ymm12, %ymm12
	vaddpd	%ymm9,  %ymm5, %ymm5
	vaddpd	%ymm10, %ymm6, %ymm6
	vaddpd	%ymm11, %ymm7, %ymm7
	vaddpd	%ymm12, %ymm8, %ymm8

	leaq	(%rsi,%r12,8), %rsi	/* next row of Y */
	incq	%rcx
	jmp	.Lk

.Lstore:
	vmovupd	%ymm1,   0(%rdi,%rdx,8)
	vmovupd	%ymm2,  32(%rdi,%rdx,8)
	vmovupd	%ymm3,  64(%rdi,%rdx,8)
	vmovupd	%ymm4,  96(%rdi,%rdx,8)
	vmovupd	%ymm5, 128(%rdi,%rdx,8)
	vmovupd	%ymm6, 160(%rdi,%rdx,8)
	vmovupd	%ymm7, 192(%rdi,%rdx,8)
	vmovupd	%ymm8, 224(%rdi,%rdx,8)
	addq	$32, %rdx
	jmp	.Lblock

	/*
	 * Remainder columns [jb, r), at most 31 of them.
	 * Zero them first, then accumulate k = 0 .. q-1 in memory.
	 */
.Ltail:
	cmpq	%r12, %rdx
	jge	.Lnextrow
	movq	%rdx, %r8		/* r8 = jb (kept for the k loop) */

.Lz:
	movq	%r12, %r9
	subq	%rdx, %r9		/* remaining columns */
	cmpq	$4, %r9
	jl	.Lz1
	vpxor	%ymm11, %ymm11, %ymm11
	vmovupd	%ymm11, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lz
.Lz1:
	testq	%r9, %r9
	jle	.Lzt
	movq	$0, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lz

.Lzt:
	xorl	%ecx, %ecx		/* k = 0 */
	movq	%r14, %rsi		/* row k of Y */

	.p2align 4
.Lkt:
	cmpq	%rbp, %rcx
	jge	.Lnextrow

	vbroadcastsd (%r10,%rcx,8), %ymm0	/* x = X[i][k] */
	movq	%r8, %rdx			/* j = jb */

	.p2align 4
.Ljt:
	movq	%r12, %r9
	subq	%rdx, %r9
	cmpq	$4, %r9
	jl	.Ljt1
	vmovupd	(%rdi,%rdx,8), %ymm1
	vmovupd	(%rsi,%rdx,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Ljt
.Ljt1:
	testq	%r9, %r9
	jle	.Lkti
	vmovsd	(%rdi,%rdx,8), %xmm1
	vmovsd	(%rsi,%rdx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Ljt

.Lkti:
	leaq	(%rsi,%r12,8), %rsi	/* next row of Y */
	incq	%rcx
	jmp	.Lkt

	/* next row of the current task */
.Lnextrow:
	leaq	(%rdi,%r12,8), %rdi	/* Zrow += r */
	leaq	(%r10,%rbp,8), %r10	/* Xrow += q */
	incq	%rax
	jmp	.Lrow

	/* next task descriptor */
.Ltask_end:
	leaq	144(%rsp), %rax
	cmpq	%rax, %r11
	jb	.Ltask

.Ldone:
	vzeroupper
	addq	$144, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
