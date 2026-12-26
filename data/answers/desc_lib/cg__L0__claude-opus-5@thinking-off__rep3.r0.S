	.section .rodata
	.align 8
.LC_SIX:
	.quad	0x4018000000000000	/* 6.0 */

	.text

/* ---------------------------------------------------------------
   MUL6:   dst[i] = 6.0 * src[i],  i = 0 .. cnt-1
   in:     %rdi = dst, %rsi = src, %rcx = cnt
   kills:  %rax, %rcx, %rdi, %rsi, %ymm0
   needs:  %ymm15 = {6.0 x 4}, %xmm14 = 6.0
   --------------------------------------------------------------- */
	.macro	MUL6
	mov	%rcx, %rax
	shr	$2, %rax
	jz	2f
1:	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	add	$32, %rsi
	add	$32, %rdi
	dec	%rax
	jnz	1b
2:	and	$3, %rcx
	jz	4f
3:	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%rcx
	jnz	3b
4:
	.endm

/* ---------------------------------------------------------------
   SUBLOOP:  dst[i] -= src[i],  i = 0 .. cnt-1
   in:       %rdi = dst, %rsi = src, %rcx = cnt
   kills:    %rax, %rcx, %rdi, %rsi, %ymm0, %ymm1
   --------------------------------------------------------------- */
	.macro	SUBLOOP
	mov	%rcx, %rax
	shr	$2, %rax
	jz	2f
1:	vmovupd	(%rdi), %ymm0
	vmovupd	(%rsi), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	add	$32, %rsi
	add	$32, %rdi
	dec	%rax
	jnz	1b
2:	and	$3, %rcx
	jz	4f
3:	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%rcx
	jnz	3b
4:
	.endm

/* ===============================================================
   double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   Frame (relative to %rbp):
      -8 .. -40  saved rbx,r12,r13,r14,r15
      -48  nx          -56  ny          -64  nz
      -72  iters (counted down)
      -80  b           -88  x
      -96  r          -104  p          -112  q
      -120 n          -128 rr
      -136 ny*nz*8    -144 nz*8
      -152 alpha      -160 beta
      -168 end of neighbour-offset list
      -200 .. -176 neighbour-offset list (up to 4 entries)

   All floating point operations are issued in exactly the same
   order as the reference C code, so the result is bit identical.
   =============================================================== */
	.globl	cg
	.type	cg, @function
cg:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$184, %rsp

	mov	%rdi, -48(%rbp)		/* nx    */
	mov	%rsi, -56(%rbp)		/* ny    */
	mov	%rdx, -64(%rbp)		/* nz    */
	mov	%rcx, -72(%rbp)		/* iters */
	mov	%r8,  -80(%rbp)		/* b     */
	mov	%r9,  -88(%rbp)		/* x     */

	vmovsd	.LC_SIX(%rip), %xmm14
	vbroadcastsd .LC_SIX(%rip), %ymm15

	mov	%rdx, %r10		/* nz*8 */
	shl	$3, %r10
	mov	%r10, -144(%rbp)
	mov	%rsi, %r10		/* ny*nz*8 */
	imul	%rdx, %r10
	shl	$3, %r10
	mov	%r10, -136(%rbp)

	mov	%rdi, %rax		/* n = nx*ny*nz */
	imul	%rsi, %rax
	imul	%rdx, %rax
	mov	%rax, -120(%rbp)

	mov	16(%rbp), %r10		/* work */
	mov	%r10, -96(%rbp)		/* r = work      */
	lea	(%r10,%rax,8), %r11
	mov	%r11, -104(%rbp)	/* p = work + n  */
	lea	(%r11,%rax,8), %r11
	mov	%r11, -112(%rbp)	/* q = work + 2n */

	/* apply(x -> q) */
	mov	-88(%rbp), %r14
	mov	-112(%rbp), %r15
	call	.Lapply

	/* r[i] = b[i] - q[i] ;  p[i] = r[i] */
	mov	-120(%rbp), %rcx
	mov	-80(%rbp), %rsi
	mov	-112(%rbp), %rdi
	mov	-96(%rbp), %r8
	mov	-104(%rbp), %r9
	mov	%rcx, %rax
	shr	$2, %rax
	jz	2f
1:	vmovupd	(%rsi), %ymm0
	vmovupd	(%rdi), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm0, (%r9)
	add	$32, %rsi
	add	$32, %rdi
	add	$32, %r8
	add	$32, %r9
	dec	%rax
	jnz	1b
2:	and	$3, %rcx
	jz	4f
3:	vmovsd	(%rsi), %xmm0
	vmovsd	(%rdi), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)
	vmovsd	%xmm0, (%r9)
	add	$8, %rsi
	add	$8, %rdi
	add	$8, %r8
	add	$8, %r9
	dec	%rcx
	jnz	3b
4:
	/* rr = dot(r,r) */
	mov	-96(%rbp), %rsi
	mov	-96(%rbp), %rdi
	mov	-120(%rbp), %rcx
	call	.Ldot
	vmovsd	%xmm0, -128(%rbp)

/* ------------------------- CG iterations ---------------------- */
.Lit:
	mov	-72(%rbp), %rax
	test	%rax, %rax
	jle	.Ldone
	dec	%rax
	mov	%rax, -72(%rbp)

	/* apply(p -> q) */
	mov	-104(%rbp), %r14
	mov	-112(%rbp), %r15
	call	.Lapply

	/* alpha = rr / dot(p,q) */
	mov	-104(%rbp), %rsi
	mov	-112(%rbp), %rdi
	mov	-120(%rbp), %rcx
	call	.Ldot
	vmovsd	-128(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -152(%rbp)
	vbroadcastsd -152(%rbp), %ymm2

	/* x[i] += alpha*p[i] ;  r[i] -= alpha*q[i] */
	mov	-120(%rbp), %rcx
	mov	-88(%rbp), %rsi		/* x */
	mov	-104(%rbp), %rdi	/* p */
	mov	-96(%rbp), %r8		/* r */
	mov	-112(%rbp), %r9		/* q */
	mov	%rcx, %rax
	shr	$2, %rax
	jz	2f
1:	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%rsi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	vmovupd	(%r9), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%r8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8)
	add	$32, %rsi
	add	$32, %rdi
	add	$32, %r8
	add	$32, %r9
	dec	%rax
	jnz	1b
2:	and	$3, %rcx
	jz	4f
3:	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	vmovsd	(%r9), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%r8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8)
	add	$8, %rsi
	add	$8, %rdi
	add	$8, %r8
	add	$8, %r9
	dec	%rcx
	jnz	3b
4:
	/* rr_new = dot(r,r) ; beta = rr_new/rr ; rr = rr_new */
	mov	-96(%rbp), %rsi
	mov	-96(%rbp), %rdi
	mov	-120(%rbp), %rcx
	call	.Ldot
	vmovsd	-128(%rbp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm0, -128(%rbp)
	vmovsd	%xmm2, -160(%rbp)
	vbroadcastsd -160(%rbp), %ymm2

	/* p[i] = r[i] + beta*p[i] */
	mov	-120(%rbp), %rcx
	mov	-104(%rbp), %rdi	/* p */
	mov	-96(%rbp), %rsi		/* r */
	mov	%rcx, %rax
	shr	$2, %rax
	jz	2f
1:	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%rsi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	add	$32, %rdi
	add	$32, %rsi
	dec	%rax
	jnz	1b
2:	and	$3, %rcx
	jz	4f
3:	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	add	$8, %rdi
	add	$8, %rsi
	dec	%rcx
	jnz	3b
4:
	jmp	.Lit

.Ldone:
	vmovsd	-128(%rbp), %xmm0
	vzeroupper
	add	$184, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/* ---------------------------------------------------------------
   .Ldot : %xmm0 = sum_{i<n} a[i]*b[i], strictly sequential order
   in: %rsi = a, %rdi = b, %rcx = n
   kills: %rax(no), %rcx, %rsi, %rdi, %xmm0, %xmm1
   --------------------------------------------------------------- */
.Ldot:
	vxorpd	%xmm0, %xmm0, %xmm0
	test	%rcx, %rcx
	jle	2f
1:	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rsi
	add	$8, %rdi
	dec	%rcx
	jnz	1b
2:	ret

/* ---------------------------------------------------------------
   .Lapply : v = A*u  (7-point stencil)
   in: %r14 = u, %r15 = v ; sizes taken from the frame
   For every grid row (fixed i,j) the row is processed as
       v = 6*u
       v -= u(i-1)  (if present)
       v -= u(i+1)  (if present)
       v -= u(j-1)  (if present)
       v -= u(j+1)  (if present)
       v[k] -= u[k-1] for k >= 1
       v[k] -= u[k+1] for k <= nz-2
   which is exactly the reference order of operations.
   --------------------------------------------------------------- */
.Lapply:
	mov	-48(%rbp), %r8		/* nx      */
	mov	-56(%rbp), %r9		/* ny      */
	mov	-136(%rbp), %r12	/* ny*nz*8 */
	mov	-144(%rbp), %r13	/* nz*8    */
	xor	%r10, %r10		/* byte offset of current row */
	xor	%rbx, %rbx		/* i */
.Lai:
	xor	%r11, %r11		/* j */
.Laj:
	lea	-200(%rbp), %rax
	test	%rbx, %rbx
	jz	11f
	mov	%r10, %rcx
	sub	%r12, %rcx
	mov	%rcx, (%rax)
	add	$8, %rax
11:	lea	1(%rbx), %rcx
	cmp	%r8, %rcx
	jge	12f
	mov	%r10, %rcx
	add	%r12, %rcx
	mov	%rcx, (%rax)
	add	$8, %rax
12:	test	%r11, %r11
	jz	13f
	mov	%r10, %rcx
	sub	%r13, %rcx
	mov	%rcx, (%rax)
	add	$8, %rax
13:	lea	1(%r11), %rcx
	cmp	%r9, %rcx
	jge	14f
	mov	%r10, %rcx
	add	%r13, %rcx
	mov	%rcx, (%rax)
	add	$8, %rax
14:	mov	%rax, -168(%rbp)

	/* v_row = 6 * u_row */
	mov	%r14, %rsi
	add	%r10, %rsi
	mov	%r15, %rdi
	add	%r10, %rdi
	mov	-64(%rbp), %rcx
	MUL6

	/* subtract neighbour rows */
	lea	-200(%rbp), %rdx
.Lnb:
	cmp	-168(%rbp), %rdx
	jae	.Lnbend
	mov	(%rdx), %rsi
	add	%r14, %rsi
	mov	%r15, %rdi
	add	%r10, %rdi
	mov	-64(%rbp), %rcx
	add	$8, %rdx
	SUBLOOP
	jmp	.Lnb
.Lnbend:
	/* k direction */
	mov	-64(%rbp), %rcx
	dec	%rcx
	jle	.Lkdone
	mov	%r14, %rsi
	add	%r10, %rsi
	mov	%r15, %rdi
	add	%r10, %rdi
	add	$8, %rdi
	SUBLOOP

	mov	-64(%rbp), %rcx
	dec	%rcx
	mov	%r14, %rsi
	add	%r10, %rsi
	add	$8, %rsi
	mov	%r15, %rdi
	add	%r10, %rdi
	SUBLOOP
.Lkdone:
	add	%r13, %r10
	inc	%r11
	cmp	%r9, %r11
	jl	.Laj
	inc	%rbx
	cmp	%r8, %rbx
	jl	.Lai
	ret

	.size	cg, .-cg
	.section .note.GNU-stack,"",@progbits
