/* call-id: 347365 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   Unpreconditioned conjugate gradients for the 3D 7-point Laplacian.

   Stack frame (relative to %rbp, set up once in cg, used by the
   internal helper routines as well):

      -8    b
      -16   x
      -24   r      (work)
      -32   p      (work + N)
      -40   ap     (work + 2N)
      -48   nx
      -56   ny
      -64   nz
      -72   N = nx*ny*nz
      -80   stride_i = ny*nz*8   (bytes)
      -88   stride_j = nz*8      (bytes)
      -96   iteration counter
      -104  rr
      -112  alpha
      -120  stencil: i counter
      -128  stencil: j counter
      -136  stencil: row base (source)
      -144  stencil: row base (destination)
      -152  rrnew
*/

	.text
	.globl	cg
	.type	cg,@function
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$176, %rsp

	movq	%rdi, -48(%rbp)		/* nx    */
	movq	%rsi, -56(%rbp)		/* ny    */
	movq	%rdx, -64(%rbp)		/* nz    */
	movq	%rcx, -96(%rbp)		/* iters */
	movq	%r8,  -8(%rbp)		/* b     */
	movq	%r9,  -16(%rbp)		/* x     */

	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, -72(%rbp)		/* N */

	movq	%rdx, %r10
	shlq	$3, %r10
	movq	%r10, -88(%rbp)		/* stride_j */

	movq	%rsi, %r11
	imulq	%rdx, %r11
	shlq	$3, %r11
	movq	%r11, -80(%rbp)		/* stride_i */

	movq	16(%rbp), %r10		/* work */
	movq	%r10, -24(%rbp)		/* r  = work        */
	leaq	(%r10,%rax,8), %r11
	movq	%r11, -32(%rbp)		/* p  = work + N    */
	leaq	(%r11,%rax,8), %r11
	movq	%r11, -40(%rbp)		/* ap = work + 2N   */

/* ---- r = A x ---- */
	movq	-16(%rbp), %rdi
	movq	-24(%rbp), %rsi
	call	.Lstencil

/* ---- r = b - r ;  p = r ---- */
	movq	-8(%rbp),  %rdi		/* b */
	movq	-24(%rbp), %rsi		/* r */
	movq	-32(%rbp), %rdx		/* p */
	movq	-72(%rbp), %rcx		/* N */
.Lin4:
	cmpq	$4, %rcx
	jb	.Lin1
	vmovupd	(%rdi), %ymm0
	vsubpd	(%rsi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdi
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lin4
.Lin1:
	testq	%rcx, %rcx
	jz	.Lindone
.Lin1l:
	vmovsd	(%rdi), %xmm0
	vsubsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lin1l
.Lindone:

/* ---- rr = r.r ---- */
	movq	-24(%rbp), %rdi
	movq	-24(%rbp), %rsi
	movq	-72(%rbp), %rdx
	call	.Ldotprod
	vmovsd	%xmm0, -104(%rbp)

	movq	-96(%rbp), %rax
	testq	%rax, %rax
	jle	.Ldone

.Literloop:
	/* ap = A p */
	movq	-32(%rbp), %rdi
	movq	-40(%rbp), %rsi
	call	.Lstencil

	/* pap = p.ap */
	movq	-32(%rbp), %rdi
	movq	-40(%rbp), %rsi
	movq	-72(%rbp), %rdx
	call	.Ldotprod

	/* alpha = rr / pap */
	vmovsd	-104(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -112(%rbp)

	/* x += alpha * p */
	movq	-16(%rbp), %rdi
	movq	-32(%rbp), %rsi
	movq	-72(%rbp), %rdx
	vmovsd	-112(%rbp), %xmm0
	call	.Laxpy

	/* r += (-alpha) * ap */
	movq	-24(%rbp), %rdi
	movq	-40(%rbp), %rsi
	movq	-72(%rbp), %rdx
	vmovsd	-112(%rbp), %xmm0
	vxorpd	.Lc_neg(%rip), %xmm0, %xmm0
	call	.Laxpy

	/* rrnew = r.r */
	movq	-24(%rbp), %rdi
	movq	-24(%rbp), %rsi
	movq	-72(%rbp), %rdx
	call	.Ldotprod
	vmovsd	%xmm0, -152(%rbp)

	/* beta = rrnew / rr ; p = r + beta*p */
	vdivsd	-104(%rbp), %xmm0, %xmm0
	movq	-32(%rbp), %rdi
	movq	-24(%rbp), %rsi
	movq	-72(%rbp), %rdx
	call	.Lscaleadd

	movq	-152(%rbp), %rax
	movq	%rax, -104(%rbp)

	decq	-96(%rbp)
	jnz	.Literloop

.Ldone:
	vmovsd	-104(%rbp), %xmm0
	vzeroupper
	movq	%rbp, %rsp
	popq	%rbp
	ret
	.size	cg, .-cg

/* ===========================================================
   .Lstencil :  out = A * u
       %rdi = u, %rsi = out
   clobbers rax,rcx,rdx,rsi,rdi,r8-r11, ymm0-ymm4, ymm11-ymm15
   =========================================================== */
.Lstencil:
	movq	%rdi, %rcx		/* moving source pointer      */
	movq	%rsi, %rdx		/* moving destination pointer */
	vbroadcastsd	.Lc_six(%rip), %ymm15
	movq	-48(%rbp), %rax
	movq	%rax, -120(%rbp)	/* i counter = nx */
.Lst_i:
	movq	-56(%rbp), %rax
	movq	%rax, -128(%rbp)	/* j counter = ny */
.Lst_j:
	/* ---- neighbour offsets and 0/1 multipliers ---- */
	vxorpd	%ymm11, %ymm11, %ymm11
	xorl	%r8d, %r8d
	movq	-120(%rbp), %rax
	cmpq	-48(%rbp), %rax		/* i counter == nx  ->  i == 0 */
	je	.Lst_m1
	movq	-80(%rbp), %r8
	negq	%r8
	vbroadcastsd	.Lc_one(%rip), %ymm11
.Lst_m1:
	vxorpd	%ymm12, %ymm12, %ymm12
	xorl	%r9d, %r9d
	cmpq	$1, -120(%rbp)		/* i counter == 1 -> i == nx-1 */
	je	.Lst_m2
	movq	-80(%rbp), %r9
	vbroadcastsd	.Lc_one(%rip), %ymm12
.Lst_m2:
	vxorpd	%ymm13, %ymm13, %ymm13
	xorl	%r10d, %r10d
	movq	-128(%rbp), %rax
	cmpq	-56(%rbp), %rax		/* j counter == ny -> j == 0 */
	je	.Lst_m3
	movq	-88(%rbp), %r10
	negq	%r10
	vbroadcastsd	.Lc_one(%rip), %ymm13
.Lst_m3:
	vxorpd	%ymm14, %ymm14, %ymm14
	xorl	%r11d, %r11d
	cmpq	$1, -128(%rbp)		/* j counter == 1 -> j == ny-1 */
	je	.Lst_m4
	movq	-88(%rbp), %r11
	vbroadcastsd	.Lc_one(%rip), %ymm14
.Lst_m4:
	movq	%rcx, -136(%rbp)	/* row start, source      */
	movq	%rdx, -144(%rbp)	/* row start, destination */
	movq	-64(%rbp), %rsi		/* k counter = nz */

	/* ---- pass A :  out = 6*c - im - ip - jm - jp ---- */
.Lst_a4:
	cmpq	$4, %rsi
	jb	.Lst_a1
	vmovupd	(%rcx), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	(%rcx,%r8), %ymm1
	vmulpd	%ymm11, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rcx,%r9), %ymm2
	vmulpd	%ymm12, %ymm2, %ymm2
	vsubpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rcx,%r10), %ymm3
	vmulpd	%ymm13, %ymm3, %ymm3
	vsubpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rcx,%r11), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4
	vsubpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %rsi
	jmp	.Lst_a4
.Lst_a1:
	testq	%rsi, %rsi
	jz	.Lst_c
.Lst_a1l:
	vmovsd	(%rcx), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%rcx,%r8), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rcx,%r9), %xmm2
	vmulsd	%xmm12, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rcx,%r10), %xmm3
	vmulsd	%xmm13, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm0, %xmm0
	vmovsd	(%rcx,%r11), %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rcx
	addq	$8, %rdx
	decq	%rsi
	jnz	.Lst_a1l

	/* ---- pass C :  subtract the two k-neighbours ---- */
.Lst_c:
	movq	-64(%rbp), %r8		/* nz */
	cmpq	$2, %r8
	jb	.Lst_rowend
	movq	-136(%rbp), %rax	/* c row base */
	movq	-144(%rbp), %rsi	/* o row base */

	/* k = 0 :  out[0] -= c[1] */
	vmovsd	8(%rax), %xmm0
	vmovsd	(%rsi), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)

	/* k = nz-1 : out[nz-1] -= c[nz-2] */
	leaq	-8(,%r8,8), %r9		/* (nz-1)*8 */
	vmovsd	-8(%rax,%r9), %xmm0
	vmovsd	(%rsi,%r9), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r9)

	movq	%r8, %r10
	subq	$2, %r10		/* interior count */
	jz	.Lst_rowend
	leaq	8(%rax), %r8		/* &c[1] */
	leaq	8(%rsi), %r9		/* &o[1] */
.Lst_c4:
	cmpq	$4, %r10
	jb	.Lst_c1
	vmovupd	(%r9), %ymm2
	vmovupd	-8(%r8), %ymm0
	vsubpd	%ymm0, %ymm2, %ymm2
	vmovupd	8(%r8), %ymm1
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r9)
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r10
	jmp	.Lst_c4
.Lst_c1:
	testq	%r10, %r10
	jz	.Lst_rowend
.Lst_c1l:
	vmovsd	(%r9), %xmm2
	vmovsd	-8(%r8), %xmm0
	vsubsd	%xmm0, %xmm2, %xmm2
	vmovsd	8(%r8), %xmm1
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%r10
	jnz	.Lst_c1l

.Lst_rowend:
	decq	-128(%rbp)
	jnz	.Lst_j
	decq	-120(%rbp)
	jnz	.Lst_i
	ret

/* ===========================================================
   .Ldotprod :  xmm0 = sum_i p1[i]*p2[i]
       %rdi = p1, %rsi = p2, %rdx = n
   =========================================================== */
.Ldotprod:
	vxorpd	%ymm0, %ymm0, %ymm0
.Ldp4:
	cmpq	$4, %rdx
	jb	.Ldp_h
	vmovupd	(%rdi), %ymm1
	vmulpd	(%rsi), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rdx
	jmp	.Ldp4
.Ldp_h:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	testq	%rdx, %rdx
	jz	.Ldp_done
.Ldp1l:
	vmovsd	(%rdi), %xmm1
	vmulsd	(%rsi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rdx
	jnz	.Ldp1l
.Ldp_done:
	ret

/* ===========================================================
   .Laxpy :  y[i] = y[i] + a*x[i]
       %rdi = y, %rsi = x, %rdx = n, xmm0 = a
   =========================================================== */
.Laxpy:
	vbroadcastsd	%xmm0, %ymm15
.Lax4:
	cmpq	$4, %rdx
	jb	.Lax1
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	(%rdi), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rdx
	jmp	.Lax4
.Lax1:
	testq	%rdx, %rdx
	jz	.Lax_done
.Lax1l:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	(%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rdx
	jnz	.Lax1l
.Lax_done:
	ret

/* ===========================================================
   .Lscaleadd :  y[i] = x[i] + a*y[i]
       %rdi = y, %rsi = x, %rdx = n, xmm0 = a
   =========================================================== */
.Lscaleadd:
	vbroadcastsd	%xmm0, %ymm15
.Lsa4:
	cmpq	$4, %rdx
	jb	.Lsa1
	vmovupd	(%rdi), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	(%rsi), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rdx
	jmp	.Lsa4
.Lsa1:
	testq	%rdx, %rdx
	jz	.Lsa_done
.Lsa1l:
	vmovsd	(%rdi), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	(%rsi), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rdx
	jnz	.Lsa1l
.Lsa_done:
	ret

	.section	.rodata
	.align	32
.Lc_six:
	.double	6.0
.Lc_one:
	.double	1.0
	.align	16
.Lc_neg:
	.quad	0x8000000000000000
	.quad	0

	.section	.note.GNU-stack,"",@progbits
