/* call-id: 515602 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)
 *
 *  conjugate gradient, 7-point Laplacian, zero Dirichlet boundary
 *
 *  work layout:  r  = work          (N doubles)
 *                p  = work +   N
 *                Ap = work + 2*N
 */

	.text
	.globl	cg
	.type	cg, @function

/* ---------------------------------------------------------------------
   stack frame (relative to %rbp), locals start below the 5 pushed regs
     -48 nx      -56 ny      -64 nz      -72 iters
     -80 b       -88 x       -96 r      -104 p     -112 Ap
    -120 ny*nz  -128 N      -136 rr    -144 alpha -152 beta
   --------------------------------------------------------------------- */

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$136, %rsp

	movq	%rdi, -48(%rbp)		/* nx    */
	movq	%rsi, -56(%rbp)		/* ny    */
	movq	%rdx, -64(%rbp)		/* nz    */
	movq	%rcx, -72(%rbp)		/* iters */
	movq	%r8,  -80(%rbp)		/* b     */
	movq	%r9,  -88(%rbp)		/* x     */
	movq	16(%rbp), %rax		/* work  */
	movq	%rax, -96(%rbp)		/* r = work */

	movq	%rsi, %rbx
	imulq	%rdx, %rbx		/* ny*nz */
	movq	%rbx, -120(%rbp)
	imulq	%rdi, %rbx		/* N */
	movq	%rbx, -128(%rbp)
	leaq	(%rax,%rbx,8), %r11
	movq	%r11, -104(%rbp)	/* p  = work + N   */
	leaq	(%r11,%rbx,8), %r11
	movq	%r11, -112(%rbp)	/* Ap = work + 2N  */

	/* ---- Ap = A*x ---- */
	movq	-88(%rbp), %rdi
	movq	-112(%rbp), %rsi
	call	.Lapply

	/* ---- r = b - Ap ; p = r ; rr = r.r ---- */
	movq	-80(%rbp),  %r8		/* b  */
	movq	-112(%rbp), %r9		/* Ap */
	movq	-96(%rbp),  %r10	/* r  */
	movq	-104(%rbp), %r11	/* p  */
	movq	-128(%rbp), %rcx	/* N  */
	movq	%rcx, %rdx
	andq	$-4, %rdx
	xorq	%rax, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
1:	cmpq	%rdx, %rax
	jge	2f
	vmovupd	(%r8,%rax,8), %ymm1
	vsubpd	(%r9,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r10,%rax,8)
	vmovupd	%ymm1, (%r11,%rax,8)
	vmulpd	%ymm1, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax
	jmp	1b
2:	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
3:	cmpq	%rcx, %rax
	jge	4f
	vmovsd	(%r8,%rax,8), %xmm1
	vsubsd	(%r9,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r10,%rax,8)
	vmovsd	%xmm1, (%r11,%rax,8)
	vmulsd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	jmp	3b
4:	vmovsd	%xmm0, -136(%rbp)	/* rr */

	movq	-72(%rbp), %r15		/* iteration counter */

/* =================== main CG loop =================== */
.Liter:
	testq	%r15, %r15
	jle	.Lfin

	/* ---- Ap = A*p ---- */
	movq	-104(%rbp), %rdi
	movq	-112(%rbp), %rsi
	call	.Lapply

	/* ---- pAp = p . Ap ---- */
	movq	-104(%rbp), %r10	/* p  */
	movq	-112(%rbp), %r11	/* Ap */
	movq	-128(%rbp), %rcx	/* N  */
	movq	%rcx, %rdx
	andq	$-4, %rdx
	xorq	%rax, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
1:	cmpq	%rdx, %rax
	jge	2f
	vmovupd	(%r10,%rax,8), %ymm1
	vmulpd	(%r11,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	1b
2:	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
3:	cmpq	%rcx, %rax
	jge	4f
	vmovsd	(%r10,%rax,8), %xmm1
	vmulsd	(%r11,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	3b
4:	/* alpha = rr / pAp */
	vmovsd	-136(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -144(%rbp)
	vbroadcastsd -144(%rbp), %ymm3

	/* ---- x += alpha*p ; r -= alpha*Ap ; rrnew = r.r ---- */
	movq	-88(%rbp), %r8		/* x */
	movq	-96(%rbp), %r9		/* r */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
5:	cmpq	%rdx, %rax
	jge	6f
	vmovupd	(%r10,%rax,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r8,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rax,8)
	vmovupd	(%r11,%rax,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vmovupd	(%r9,%rax,8), %ymm4
	vsubpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r9,%rax,8)
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	5b
6:	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
7:	cmpq	%rcx, %rax
	jge	8f
	vmovsd	(%r10,%rax,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r8,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%r9,%rax,8), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%rax,8)
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	jmp	7b
8:	/* beta = rrnew / rr ; rr = rrnew */
	vmovsd	-136(%rbp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm0, -136(%rbp)
	vmovsd	%xmm2, -152(%rbp)
	vbroadcastsd -152(%rbp), %ymm3

	/* ---- p = r + beta*p ---- */
	xorq	%rax, %rax
9:	cmpq	%rdx, %rax
	jge	10f
	vmovupd	(%r10,%rax,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r9,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r10,%rax,8)
	addq	$4, %rax
	jmp	9b
10:	cmpq	%rcx, %rax
	jge	11f
	vmovsd	(%r10,%rax,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r9,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r10,%rax,8)
	incq	%rax
	jmp	10b
11:	decq	%r15
	jmp	.Liter

.Lfin:
	vmovsd	-136(%rbp), %xmm0
	vzeroupper
	addq	$136, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ---------------------------------------------------------------------
   internal helper:  out = A * u
     in:  %rdi = u, %rsi = out    (uses cg's frame via %rbp)
     clobbers: rax,rcx,rdx,rsi,rdi,r8-r14,rbx, ymm0-ymm15   (keeps r15)
   --------------------------------------------------------------------- */
.Lapply:
	movq	%rdi, %r8		/* pu : running line pointer in u   */
	movq	%rsi, %r9		/* po : running line pointer in out */
	movq	-64(%rbp), %r14		/* nz */
	vbroadcastsd .LC6(%rip), %ymm12		/* 6.0 */
	vbroadcastsd .LC1(%rip), %ymm15		/* 1.0 */
	vxorpd	%ymm14, %ymm14, %ymm14		/* 0.0 */
	xorq	%rbx, %rbx		/* i */
.LAi:
	cmpq	-48(%rbp), %rbx
	jge	.LAdone
	xorq	%rcx, %rcx		/* j */
.LAj:
	cmpq	-56(%rbp), %rcx
	jge	.LAjdone

	/* neighbour line pointers + presence factors */
	movq	%r8, %r10		/* i-1 */
	vmovapd	%ymm14, %ymm8
	testq	%rbx, %rbx
	jz	1f
	movq	-120(%rbp), %rax
	negq	%rax
	leaq	(%r8,%rax,8), %r10
	vmovapd	%ymm15, %ymm8
1:	movq	%r8, %r11		/* i+1 */
	vmovapd	%ymm14, %ymm9
	movq	-48(%rbp), %rax
	decq	%rax
	cmpq	%rax, %rbx
	jge	2f
	movq	-120(%rbp), %rax
	leaq	(%r8,%rax,8), %r11
	vmovapd	%ymm15, %ymm9
2:	movq	%r8, %r12		/* j-1 */
	vmovapd	%ymm14, %ymm10
	testq	%rcx, %rcx
	jz	3f
	movq	%r14, %rax
	negq	%rax
	leaq	(%r8,%rax,8), %r12
	vmovapd	%ymm15, %ymm10
3:	movq	%r8, %r13		/* j+1 */
	vmovapd	%ymm14, %ymm11
	movq	-56(%rbp), %rax
	decq	%rax
	cmpq	%rax, %rcx
	jge	4f
	leaq	(%r8,%r14,8), %r13
	vmovapd	%ymm15, %ymm11

4:	/* pass 1: po[k] = 6*pu[k] - im - ip - jm - jp */
	movq	%r14, %rdx
	andq	$-4, %rdx
	xorq	%rax, %rax
5:	cmpq	%rdx, %rax
	jge	6f
	vmovupd	(%r8,%rax,8), %ymm0
	vmulpd	%ymm12, %ymm0, %ymm0
	vmovupd	(%r10,%rax,8), %ymm1
	vmulpd	%ymm8, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm9, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r12,%rax,8), %ymm1
	vmulpd	%ymm10, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	%ymm11, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rax,8)
	addq	$4, %rax
	jmp	5b
6:	cmpq	%r14, %rax
	jge	7f
	vmovsd	(%r8,%rax,8), %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vmovsd	(%r10,%rax,8), %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r12,%rax,8), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	jmp	6b

7:	/* pass 2a: po[k] -= pu[k-1], k = 1 .. nz-1 */
	movq	%r14, %rsi
	decq	%rsi			/* m = nz-1 */
	movq	%rsi, %rdx
	andq	$-4, %rdx
	xorq	%rax, %rax
8:	cmpq	%rdx, %rax
	jge	9f
	vmovupd	8(%r9,%rax,8), %ymm0
	vsubpd	(%r8,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, 8(%r9,%rax,8)
	addq	$4, %rax
	jmp	8b
9:	cmpq	%rsi, %rax
	jge	10f
	vmovsd	8(%r9,%rax,8), %xmm0
	vsubsd	(%r8,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, 8(%r9,%rax,8)
	incq	%rax
	jmp	9b

10:	/* pass 2b: po[k] -= pu[k+1], k = 0 .. nz-2 */
	xorq	%rax, %rax
11:	cmpq	%rdx, %rax
	jge	12f
	vmovupd	(%r9,%rax,8), %ymm0
	vsubpd	8(%r8,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rax,8)
	addq	$4, %rax
	jmp	11b
12:	cmpq	%rsi, %rax
	jge	13f
	vmovsd	(%r9,%rax,8), %xmm0
	vsubsd	8(%r8,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	jmp	12b

13:	/* next line */
	leaq	(%r8,%r14,8), %r8
	leaq	(%r9,%r14,8), %r9
	incq	%rcx
	jmp	.LAj
.LAjdone:
	incq	%rbx
	jmp	.LAi
.LAdone:
	ret

	.size	cg, .-cg

	.section	.rodata
	.align	8
.LC6:	.double	6.0
.LC1:	.double	1.0
	.section	.note.GNU-stack,"",@progbits
