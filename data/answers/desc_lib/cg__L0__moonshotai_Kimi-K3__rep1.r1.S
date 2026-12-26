/* double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * System V AMD64: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x,
 *                 work = 7th argument, on stack.
 *
 * work layout: r = work, p = work + n, q = work + 2*n, n = nx*ny*nz.
 *
 * apply(u,v) is done as v = 6u followed by six contiguous "shifted
 * subtract" passes implementing the 7-point 3-D Laplacian:
 *   v[t+slab] -= u[t]            t in [0, n-slab)        (i-1)
 *   v[t]      -= u[t+slab]       t in [0, n-slab)        (i+1)
 *   per i-slab (base = i*slab):
 *     v[base+nz+t] -= u[base+t]      t in [0, slab-nz)   (j-1)
 *     v[base+t]    -= u[base+nz+t]   t in [0, slab-nz)   (j+1)
 *   per k-row (base = row*nz):
 *     v[base+1+t] -= u[base+t]       t in [0, nz-1)      (k-1)
 *     v[base+t]   -= u[base+1+t]     t in [0, nz-1)      (k+1)
 * (slab = ny*nz.)  Empty ranges do no work, so all boundary cases
 * (nx, ny or nz == 1, etc.) fall out naturally.
 *
 * Persistent registers: rbx=nx, r12=ny, r13=nz, r14=slab, r15=n,
 *                       ymm5 = 6.0 (all lanes), xmm6 = rr.
 * Stack slots: -56=work, -64=b, -72=x, -80=iters, -88=iteration counter.
 */

	.text
	.globl	cg
	.type	cg, @function

/* dst[t] -= src[t] for t in [0,len).  r9=dst, r10=src, r11=len.
   Clobbers rax, rcx, ymm0, ymm1. */
	.macro	VSUB
	xor	%rax, %rax
	mov	%r11, %rcx
	and	$-4, %rcx
	cmp	%rcx, %rax
	jae	.Lvsub_tail\@
.Lvsub_v\@:
	vmovupd	(%r10,%rax,8), %ymm0
	vmovupd	(%r9,%rax,8), %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rax,8)
	add	$4, %rax
	cmp	%rcx, %rax
	jb	.Lvsub_v\@
.Lvsub_tail\@:
	cmp	%r11, %rax
	jae	.Lvsub_done\@
.Lvsub_s\@:
	vmovsd	(%r10,%rax,8), %xmm0
	vmovsd	(%r9,%rax,8), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rax,8)
	inc	%rax
	cmp	%r11, %rax
	jb	.Lvsub_s\@
.Lvsub_done\@:
	.endm

/* apply(rdi=u, rsi=v).
   Clobbers rax, rcx, rdx, r8, r9, r10, r11, ymm0, ymm1. */
	.macro	APPLY
	/* v = 6u */
	xor	%rax, %rax
	mov	%r15, %rcx
	and	$-4, %rcx
	cmp	%rcx, %rax
	jae	.La_init_t\@
.La_init_v\@:
	vmovupd	(%rdi,%rax,8), %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rax,8)
	add	$4, %rax
	cmp	%rcx, %rax
	jb	.La_init_v\@
.La_init_t\@:
	cmp	%r15, %rax
	jae	.La_init_d\@
.La_init_s\@:
	vmovsd	(%rdi,%rax,8), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)
	inc	%rax
	cmp	%r15, %rax
	jb	.La_init_s\@
.La_init_d\@:
	/* i-1: v[t+slab] -= u[t], t in [0, n-slab) */
	mov	%r15, %r11
	sub	%r14, %r11
	lea	(%rsi,%r14,8), %r9
	mov	%rdi, %r10
	VSUB
	/* i+1: v[t] -= u[t+slab], t in [0, n-slab) */
	mov	%r15, %r11
	sub	%r14, %r11
	mov	%rsi, %r9
	lea	(%rdi,%r14,8), %r10
	VSUB
	/* j directions, per i-slab */
	mov	%r14, %rdx
	sub	%r13, %rdx		/* L = slab - nz */
	test	%rdx, %rdx
	jle	.La_j_done\@
	xor	%r8, %r8		/* i */
.La_j_loop\@:
	mov	%r8, %rax
	imul	%r14, %rax		/* base = i*slab */
	lea	(%rax,%r13), %rcx	/* base + nz */
	lea	(%rsi,%rcx,8), %r9
	lea	(%rdi,%rax,8), %r10
	mov	%rdx, %r11
	VSUB				/* v[base+nz+t] -= u[base+t] */
	mov	%r8, %rax
	imul	%r14, %rax
	lea	(%rax,%r13), %rcx
	lea	(%rsi,%rax,8), %r9
	lea	(%rdi,%rcx,8), %r10
	mov	%rdx, %r11
	VSUB				/* v[base+t] -= u[base+nz+t] */
	inc	%r8
	cmp	%rbx, %r8
	jb	.La_j_loop\@
.La_j_done\@:
	/* k directions, per row */
	lea	-1(%r13), %rdx
	test	%rdx, %rdx		/* L = nz-1 */
	jle	.La_k_done\@
	mov	%rbx, %rdx
	imul	%r12, %rdx		/* rows = nx*ny */
	xor	%r8, %r8		/* row index */
.La_k_loop\@:
	mov	%r8, %rax
	imul	%r13, %rax		/* base = row*nz */
	lea	1(%rax), %rcx		/* base + 1 */
	lea	(%rsi,%rcx,8), %r9
	lea	(%rdi,%rax,8), %r10
	lea	-1(%r13), %r11
	VSUB				/* v[base+1+t] -= u[base+t] */
	mov	%r8, %rax
	imul	%r13, %rax
	lea	1(%rax), %rcx
	lea	(%rsi,%rax,8), %r9
	lea	(%rdi,%rcx,8), %r10
	lea	-1(%r13), %r11
	VSUB				/* v[base+t] -= u[base+1+t] */
	inc	%r8
	cmp	%rdx, %r8
	jb	.La_k_loop\@
.La_k_done\@:
	.endm

/* dot(n=r15, r9=a, r10=b) -> xmm0.
   Clobbers rax, rcx, ymm0-ymm3. */
	.macro	DOT
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	xor	%rax, %rax
	mov	%r15, %rcx
	and	$-8, %rcx
	cmp	%rcx, %rax
	jae	.Ld_mid\@
.Ld_v\@:
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	(%r10,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r9,%rax,8), %ymm3
	vmulpd	32(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$8, %rax
	cmp	%rcx, %rax
	jb	.Ld_v\@
.Ld_mid\@:
	vaddpd	%ymm1, %ymm0, %ymm0
	mov	%r15, %rcx
	and	$-4, %rcx
	cmp	%rcx, %rax
	jae	.Ld_h\@
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	(%r10,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax
.Ld_h\@:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ld_s\@:
	cmp	%r15, %rax
	jae	.Ld_done\@
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	(%r10,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rax
	jmp	.Ld_s\@
.Ld_done\@:
	.endm

cg:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$56, %rsp

	mov	%rsi, %rax
	imul	%rdx, %rax		/* ny*nz */
	mov	%rax, %r14		/* slab */
	imul	%rdi, %rax		/* n = nx*ny*nz */
	mov	%rax, %r15
	mov	%rdi, %rbx		/* nx */
	mov	%rsi, %r12		/* ny */
	mov	%rdx, %r13		/* nz */
	mov	%r8, -64(%rbp)		/* b */
	mov	%r9, -72(%rbp)		/* x */
	mov	16(%rbp), %rax		/* 7th argument */
	mov	%rax, -56(%rbp)		/* work */
	mov	%rcx, -80(%rbp)		/* iters */
	vbroadcastsd .LC6(%rip), %ymm5

	/* apply(x, q) */
	mov	-72(%rbp), %rdi		/* u = x */
	mov	-56(%rbp), %rsi
	lea	(%rsi,%r15,8), %rax
	lea	(%rax,%r15,8), %rsi	/* v = q = work + 2n */
	APPLY

	/* r[i] = b[i] - q[i]; p[i] = r[i] */
	mov	-56(%rbp), %r8		/* r */
	lea	(%r8,%r15,8), %r9	/* p */
	lea	(%r9,%r15,8), %r10	/* q */
	mov	-64(%rbp), %r11		/* b */
	xor	%rax, %rax
	mov	%r15, %rcx
	and	$-4, %rcx
	jmp	.Li_cmp
.Li_v:
	vmovupd	(%r11,%rax,8), %ymm0
	vsubpd	(%r10,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax,8)
	vmovupd	%ymm0, (%r9,%rax,8)
	add	$4, %rax
.Li_cmp:
	cmp	%rcx, %rax
	jb	.Li_v
.Li_t:
	cmp	%r15, %rax
	jae	.Li_d
	vmovsd	(%r11,%rax,8), %xmm0
	vsubsd	(%r10,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)
	vmovsd	%xmm0, (%r9,%rax,8)
	inc	%rax
	jmp	.Li_t
.Li_d:

	/* rr = dot(n, r, r) */
	mov	%r8, %r9
	mov	%r8, %r10
	DOT
	vmovaps	%xmm0, %xmm6		/* rr */

	movq	$0, -88(%rbp)		/* it = 0 */
.Lit_loop:
	mov	-88(%rbp), %rax
	cmp	-80(%rbp), %rax
	jge	.Ldone

	/* apply(p, q) */
	mov	-56(%rbp), %rax
	lea	(%rax,%r15,8), %rdi	/* u = p */
	lea	(%rdi,%r15,8), %rsi	/* v = q */
	APPLY

	/* dot(n, p, q) -> xmm0 */
	mov	-56(%rbp), %rax
	lea	(%rax,%r15,8), %r9	/* p */
	lea	(%r9,%r15,8), %r10	/* q */
	DOT

	vdivsd	%xmm0, %xmm6, %xmm1	/* alpha = rr / dot(p,q) */
	vbroadcastsd %xmm1, %ymm4

	/* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
	mov	-56(%rbp), %r8		/* r */
	lea	(%r8,%r15,8), %r9	/* p */
	lea	(%r9,%r15,8), %r10	/* q */
	mov	-72(%rbp), %r11		/* x */
	xor	%rax, %rax
	mov	%r15, %rcx
	and	$-4, %rcx
	jmp	.Lu_cmp
.Lu_v:
	vmovupd	(%r10,%rax,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0	/* alpha*q */
	vmovupd	(%r8,%rax,8), %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1	/* r - alpha*q */
	vmovupd	%ymm1, (%r8,%rax,8)
	vmovupd	(%r9,%rax,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0	/* alpha*p */
	vaddpd	(%r11,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	add	$4, %rax
.Lu_cmp:
	cmp	%rcx, %rax
	jb	.Lu_v
.Lu_t:
	cmp	%r15, %rax
	jae	.Lu_d
	vmovsd	(%r10,%rax,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	(%r8,%rax,8), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	vmovsd	(%r9,%rax,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	(%r11,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	inc	%rax
	jmp	.Lu_t
.Lu_d:

	/* rr_new = dot(n, r, r) */
	mov	-56(%rbp), %r9
	mov	%r9, %r10
	DOT
	vdivsd	%xmm6, %xmm0, %xmm7	/* beta = rr_new / rr */
	vmovaps	%xmm0, %xmm6		/* rr = rr_new */
	vbroadcastsd %xmm7, %ymm4

	/* p[i] = r[i] + beta*p[i] */
	mov	-56(%rbp), %r8		/* r */
	lea	(%r8,%r15,8), %r9	/* p */
	xor	%rax, %rax
	mov	%r15, %rcx
	and	$-4, %rcx
	jmp	.Lp_cmp
.Lp_v:
	vmovupd	(%r9,%rax,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	(%r8,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rax,8)
	add	$4, %rax
.Lp_cmp:
	cmp	%rcx, %rax
	jb	.Lp_v
.Lp_t:
	cmp	%r15, %rax
	jae	.Lp_d
	vmovsd	(%r9,%rax,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	(%r8,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	inc	%rax
	jmp	.Lp_t
.Lp_d:

	incq	-88(%rbp)
	jmp	.Lit_loop

.Ldone:
	vmovaps	%xmm6, %xmm0		/* return rr */
	vzeroupper
	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	cg, .-cg

	.section .rodata
	.p2align 3
.LC6:
	.double	6.0

	.section .note.GNU-stack,"",@progbits
