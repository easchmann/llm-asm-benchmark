/* call-id: 508973
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian.
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

	.section .rodata
	.align	32
.LC_ones:
	.quad	-1, -1, -1, -1
.LC_six:
	.double	6.0

	.text
	.globl	cg
	.type	cg, @function

/* ---------------------------------------------------------------
 * macro: planar part, scalar
 *   xmm0 = 6*uc[k] - mask_im*pim[k] - mask_ip*pip[k]
 *                  - mask_jm*pjm[k] - mask_jp*pjp[k]
 *   rsi = uc, rax = pim, rcx = pip, rdx = pjm, r8 = pjp, r9 = k
 *   xmm3 = 6.0, xmm4..xmm7 = masks (all-ones or zero)
 * --------------------------------------------------------------- */
.macro PLANAR_S
	vmovsd	(%rsi,%r9,8), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vmovsd	(%rax,%r9,8), %xmm1
	vandpd	%xmm4, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rcx,%r9,8), %xmm1
	vandpd	%xmm5, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rdx,%r9,8), %xmm1
	vandpd	%xmm6, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r8,%r9,8), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
.endm

/* planar part, 4 doubles at a time */
.macro PLANAR_V
	vmovupd	(%rsi,%r9,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rax,%r9,8), %ymm1
	vandpd	%ymm4, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rcx,%r9,8), %ymm1
	vandpd	%ymm5, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rdx,%r9,8), %ymm1
	vandpd	%ymm6, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r8,%r9,8), %ymm1
	vandpd	%ymm7, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
.endm

/* ===============================================================
 * frame layout (relative to rbp)
 *   -8   nx
 *   -16  ny
 *   -24  nz
 *   -32  n   = nx*ny*nz
 *   -40  x
 *   -48  b
 *   -56  r   = work
 *   -64  p   = work + n
 *   -72  ap  = work + 2n
 *   -80  iteration counter
 *   -88  rr
 *   -96  alpha
 *   -104 strideI = ny*nz*8
 *   -112 strideJ = nz*8
 * =============================================================== */
cg:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp
	sub	$136, %rsp

	mov	%rdi, -8(%rbp)			/* nx    */
	mov	%rsi, -16(%rbp)			/* ny    */
	mov	%rdx, -24(%rbp)			/* nz    */
	mov	%rcx, -80(%rbp)			/* iters */
	mov	%r8,  -48(%rbp)			/* b     */
	mov	%r9,  -40(%rbp)			/* x     */
	mov	56(%rbp), %r10			/* work  */

	mov	%rdi, %rax
	imul	%rsi, %rax
	imul	%rdx, %rax
	mov	%rax, -32(%rbp)			/* n */

	mov	%r10, -56(%rbp)			/* r  = work      */
	lea	(%r10,%rax,8), %r11
	mov	%r11, -64(%rbp)			/* p  = work + n  */
	lea	(%r11,%rax,8), %r11
	mov	%r11, -72(%rbp)			/* ap = work + 2n */

	mov	%rdx, %r11
	shl	$3, %r11
	mov	%r11, -112(%rbp)		/* strideJ = nz*8     */
	imul	%rsi, %r11
	mov	%r11, -104(%rbp)		/* strideI = ny*nz*8  */

/* ap = A x ; r = p = b - ap ; rr = r.r */
	mov	-72(%rbp), %rdi
	mov	-40(%rbp), %rsi
	call	.Lspmv

	mov	-56(%rbp), %rdi
	mov	-64(%rbp), %rsi
	mov	-48(%rbp), %rdx
	mov	-72(%rbp), %rcx
	mov	-32(%rbp), %r8
	call	.Linitr

	mov	-56(%rbp), %rdi
	mov	-56(%rbp), %rsi
	mov	-32(%rbp), %rdx
	call	.Ldot
	vmovsd	%xmm0, -88(%rbp)

/* ---------------- main iteration ---------------- */
.Lmain:
	cmpq	$0, -80(%rbp)
	jle	.Ldone

	/* ap = A p */
	mov	-72(%rbp), %rdi
	mov	-64(%rbp), %rsi
	call	.Lspmv

	/* pap = p.ap */
	mov	-64(%rbp), %rdi
	mov	-72(%rbp), %rsi
	mov	-32(%rbp), %rdx
	call	.Ldot

	/* alpha = rr / pap */
	vmovsd	-88(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -96(%rbp)

	/* x += alpha * p */
	mov	-40(%rbp), %rdi
	mov	-64(%rbp), %rsi
	mov	-32(%rbp), %rdx
	vmovsd	-96(%rbp), %xmm0
	call	.Laxpy

	/* r += (-alpha) * ap */
	mov	-56(%rbp), %rdi
	mov	-72(%rbp), %rsi
	mov	-32(%rbp), %rdx
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	-96(%rbp), %xmm0
	vsubsd	%xmm0, %xmm1, %xmm0
	call	.Laxpy

	/* rrnew = r.r */
	mov	-56(%rbp), %rdi
	mov	-56(%rbp), %rsi
	mov	-32(%rbp), %rdx
	call	.Ldot

	vmovapd	%xmm0, %xmm2			/* rrnew */
	vdivsd	-88(%rbp), %xmm0, %xmm0		/* beta  */
	vmovsd	%xmm2, -88(%rbp)		/* rr = rrnew */

	/* p = r + beta * p */
	mov	-64(%rbp), %rdi
	mov	-56(%rbp), %rsi
	mov	-32(%rbp), %rdx
	call	.Lxpby

	decq	-80(%rbp)
	jmp	.Lmain

.Ldone:
	vmovsd	-88(%rbp), %xmm0
	vzeroupper
	mov	%rbp, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/* ===============================================================
 * .Linitr: rdi=r, rsi=p, rdx=b, rcx=ap, r8=n
 *          t = b - ap ; r[i] = t ; p[i] = t
 * =============================================================== */
.Linitr:
	xor	%rax, %rax
	mov	%r8, %r9
	sub	$4, %r9
	jmp	2f
1:
	vmovupd	(%rdx,%rax,8), %ymm0
	vsubpd	(%rcx,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	vmovupd	%ymm0, (%rsi,%rax,8)
	add	$4, %rax
2:
	cmp	%r9, %rax
	jle	1b
3:
	cmp	%r8, %rax
	jge	4f
	vmovsd	(%rdx,%rax,8), %xmm0
	vsubsd	(%rcx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	vmovsd	%xmm0, (%rsi,%rax,8)
	inc	%rax
	jmp	3b
4:
	ret

/* ===============================================================
 * .Ldot: rdi=a, rsi=b, rdx=n  ->  xmm0 = sum a[i]*b[i]
 * =============================================================== */
.Ldot:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	xor	%rax, %rax
	mov	%rdx, %rcx
	sub	$8, %rcx
	jmp	2f
1:
	vmovupd	(%rdi,%rax,8), %ymm2
	vmulpd	(%rsi,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rdi,%rax,8), %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$8, %rax
2:
	cmp	%rcx, %rax
	jle	1b

	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
3:
	cmp	%rdx, %rax
	jge	4f
	vmovsd	(%rdi,%rax,8), %xmm2
	vmulsd	(%rsi,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	inc	%rax
	jmp	3b
4:
	ret

/* ===============================================================
 * .Laxpy: rdi=y, rsi=x, rdx=n, xmm0=a   ->  y[i] += a*x[i]
 * =============================================================== */
.Laxpy:
	vbroadcastsd %xmm0, %ymm0
	xor	%rax, %rax
	mov	%rdx, %rcx
	sub	$8, %rcx
	jmp	2f
1:
	vmovupd	(%rsi,%rax,8), %ymm1
	vmovupd	32(%rsi,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%rdi,%rax,8), %ymm1, %ymm1
	vaddpd	32(%rdi,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm1, (%rdi,%rax,8)
	vmovupd	%ymm2, 32(%rdi,%rax,8)
	add	$8, %rax
2:
	cmp	%rcx, %rax
	jle	1b
3:
	cmp	%rdx, %rax
	jge	4f
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdi,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rax,8)
	inc	%rax
	jmp	3b
4:
	ret

/* ===============================================================
 * .Lxpby: rdi=p, rsi=r, rdx=n, xmm0=beta  ->  p[i] = r[i] + beta*p[i]
 * =============================================================== */
.Lxpby:
	vbroadcastsd %xmm0, %ymm0
	xor	%rax, %rax
	mov	%rdx, %rcx
	sub	$8, %rcx
	jmp	2f
1:
	vmovupd	(%rdi,%rax,8), %ymm1
	vmovupd	32(%rdi,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%rsi,%rax,8), %ymm1, %ymm1
	vaddpd	32(%rsi,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm1, (%rdi,%rax,8)
	vmovupd	%ymm2, 32(%rdi,%rax,8)
	add	$8, %rax
2:
	cmp	%rcx, %rax
	jle	1b
3:
	cmp	%rdx, %rax
	jge	4f
	vmovsd	(%rdi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rsi,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rax,8)
	inc	%rax
	jmp	3b
4:
	ret

/* ===============================================================
 * .Lspmv: rdi = v (out), rsi = u (in);  v = A u
 *   grid dimensions are read from the frame.
 * =============================================================== */
.Lspmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	vbroadcastsd .LC_six(%rip), %ymm3
	mov	-24(%rbp), %r14			/* nz */
	xor	%r12, %r12			/* i = 0 */

.Lsp_i:
	/* i-1 neighbour */
	xor	%rbx, %rbx
	vxorpd	%xmm4, %xmm4, %xmm4
	test	%r12, %r12
	jz	1f
	mov	-104(%rbp), %rbx
	neg	%rbx
	vmovupd	.LC_ones(%rip), %ymm4
1:
	/* i+1 neighbour */
	xor	%r15, %r15
	vxorpd	%xmm5, %xmm5, %xmm5
	mov	-8(%rbp), %r9			/* nx */
	dec	%r9
	cmp	%r9, %r12
	jge	2f
	mov	-104(%rbp), %r15
	vmovupd	.LC_ones(%rip), %ymm5
2:
	xor	%r13, %r13			/* j = 0 */

.Lsp_j:
	mov	%rsi, %rax
	add	%rbx, %rax			/* pim */
	mov	%rsi, %rcx
	add	%r15, %rcx			/* pip */
	mov	%rsi, %rdx			/* pjm (default: self) */
	mov	%rsi, %r8			/* pjp (default: self) */
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7

	test	%r13, %r13
	jz	3f
	mov	-112(%rbp), %r9
	sub	%r9, %rdx
	vmovupd	.LC_ones(%rip), %ymm6
3:
	mov	-16(%rbp), %r9			/* ny */
	dec	%r9
	cmp	%r9, %r13
	jge	4f
	mov	-112(%rbp), %r9
	add	%r9, %r8
	vmovupd	.LC_ones(%rip), %ymm7
4:
	call	.Ldo_row

	mov	-112(%rbp), %r9
	add	%r9, %rsi
	add	%r9, %rdi
	inc	%r13
	cmp	-16(%rbp), %r13
	jl	.Lsp_j

	inc	%r12
	cmp	-8(%rbp), %r12
	jl	.Lsp_i

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

/* ---------------------------------------------------------------
 * .Ldo_row: one row of nz points.
 *   rdi = v row, rsi = u row, rax/rcx/rdx/r8 = neighbour rows,
 *   ymm3 = 6.0, ymm4..7 = neighbour masks, r14 = nz.
 *   clobbers r9, r10, ymm0..ymm2 only.
 * --------------------------------------------------------------- */
.Ldo_row:
	xor	%r9, %r9			/* k = 0 */
	PLANAR_S
	cmp	$1, %r14
	je	.Ldr_st0
	vmovsd	8(%rsi), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
.Ldr_st0:
	vmovsd	%xmm0, (%rdi)
	cmp	$1, %r14
	je	.Ldr_ret

	/* vectorised interior: k = 1 .. nz-5 (step 4) */
	mov	$1, %r9
	mov	%r14, %r10
	sub	$5, %r10
	jmp	.Ldr_vchk
.Ldr_vloop:
	PLANAR_V
	vmovupd	-8(%rsi,%r9,8), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rsi,%r9,8), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%r9,8)
	add	$4, %r9
.Ldr_vchk:
	cmp	%r10, %r9
	jle	.Ldr_vloop

	/* scalar interior remainder: up to k = nz-2 */
	mov	%r14, %r10
	sub	$2, %r10
	jmp	.Ldr_schk
.Ldr_sloop:
	PLANAR_S
	vmovsd	-8(%rsi,%r9,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%rsi,%r9,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%r9,8)
	inc	%r9
.Ldr_schk:
	cmp	%r10, %r9
	jle	.Ldr_sloop

	/* last point k = nz-1 */
	mov	%r14, %r9
	dec	%r9
	PLANAR_S
	vmovsd	-8(%rsi,%r9,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%r9,8)
.Ldr_ret:
	ret

	.size	cg, .-cg
