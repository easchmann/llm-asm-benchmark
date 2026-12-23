/* cg: conjugate gradient on a 7-point 3D stencil, x86-64 AVX2 (no AVX-512) */

	.section .rodata
	.align	8
.Lsix:
	.double	6.0

	.text
	.globl	cg
	.type	cg, @function

/*
 * Stack layout (offsets from %rbp):
 *   -8   nx
 *  -16   ny
 *  -24   nz
 *  -32   n            = nx*ny*nz
 *  -40   nzb          = nz*8
 *  -48   nynzb        = ny*nz*8
 *  -56   iters
 *  -64   b
 *  -72   x
 *  -80   r
 *  -88   p
 *  -96   q
 * -104   rr
 * -112   alpha
 * -120   apply u
 * -128   apply v
 * -136   apply oim (byte offset of i-1 row, 0 if absent)
 * -144   apply oip
 * -152   apply ojm
 * -160   apply ojp
 * -168   it
 * -176   beta
 *
 *  incoming 7th argument "work" at 56(%rbp)
 */

cg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	subq	$192, %rsp

	movq	%rdi, -8(%rbp)		/* nx */
	movq	%rsi, -16(%rbp)		/* ny */
	movq	%rdx, -24(%rbp)		/* nz */
	movq	%rcx, -56(%rbp)		/* iters */
	movq	%r8,  -64(%rbp)		/* b */
	movq	%r9,  -72(%rbp)		/* x */
	movq	56(%rbp), %r10		/* work */

	movq	%rsi, %rax
	imulq	%rdx, %rax		/* ny*nz */
	movq	%rax, %r11
	imulq	%rdi, %rax		/* n */
	movq	%rax, -32(%rbp)
	movq	%rdx, %rcx
	shlq	$3, %rcx
	movq	%rcx, -40(%rbp)		/* nzb */
	movq	%r11, %rcx
	shlq	$3, %rcx
	movq	%rcx, -48(%rbp)		/* nynzb */

	movq	%r10, -80(%rbp)		/* r = work */
	leaq	(%r10,%rax,8), %r11
	movq	%r11, -88(%rbp)		/* p = work + n */
	leaq	(%r11,%rax,8), %r11
	movq	%r11, -96(%rbp)		/* q = work + 2n */

/* ---- apply(nx,ny,nz,x,q) ---- */
	movq	-72(%rbp), %rax
	movq	%rax, -120(%rbp)
	movq	-96(%rbp), %rax
	movq	%rax, -128(%rbp)
	call	.Lapply

/* ---- r[i] = b[i]-q[i]; p[i] = r[i] ---- */
	movq	-64(%rbp), %rdi		/* b */
	movq	-96(%rbp), %rsi		/* q */
	movq	-80(%rbp), %rdx		/* r */
	movq	-88(%rbp), %rcx		/* p */
	movq	-32(%rbp), %r8		/* n */
	xorq	%rax, %rax
	movq	%r8, %r9
	subq	$4, %r9
	cmpq	%r9, %rax
	jg	.L1tail
.L1v:
	vmovupd	(%rdi,%rax,8), %ymm0
	vmovupd	(%rsi,%rax,8), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jle	.L1v
.L1tail:
	cmpq	%r8, %rax
	jge	.L1done
.L1s:
	vmovsd	(%rdi,%rax,8), %xmm0
	vsubsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%r8, %rax
	jl	.L1s
.L1done:

/* ---- rr = dot(n,r,r) ---- */
	movq	-80(%rbp), %rdi
	movq	%rdi, %rsi
	movq	-32(%rbp), %rdx
	call	.Ldot
	vmovsd	%xmm0, -104(%rbp)

	movq	$0, -168(%rbp)
.Lit:
	movq	-168(%rbp), %rax
	cmpq	-56(%rbp), %rax
	jge	.Ldone

/* ---- apply(nx,ny,nz,p,q) ---- */
	movq	-88(%rbp), %rax
	movq	%rax, -120(%rbp)
	movq	-96(%rbp), %rax
	movq	%rax, -128(%rbp)
	call	.Lapply

/* ---- alpha = rr / dot(n,p,q) ---- */
	movq	-88(%rbp), %rdi
	movq	-96(%rbp), %rsi
	movq	-32(%rbp), %rdx
	call	.Ldot
	vmovsd	-104(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -112(%rbp)
	vbroadcastsd -112(%rbp), %ymm15

/* ---- x += alpha*p ; r -= alpha*q ---- */
	movq	-72(%rbp), %rdi		/* x */
	movq	-88(%rbp), %rsi		/* p */
	movq	-80(%rbp), %rdx		/* r */
	movq	-96(%rbp), %rcx		/* q */
	movq	-32(%rbp), %r8
	xorq	%rax, %rax
	movq	%r8, %r9
	subq	$4, %r9
	cmpq	%r9, %rax
	jg	.L2tail
.L2v:
	vmovupd	(%rsi,%rax,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	(%rdi,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	vmovupd	(%rcx,%rax,8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	(%rdx,%rax,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jle	.L2v
.L2tail:
	cmpq	%r8, %rax
	jge	.L2done
.L2s:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	vmovsd	(%rcx,%rax,8), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vmovsd	(%rdx,%rax,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	cmpq	%r8, %rax
	jl	.L2s
.L2done:

/* ---- rr_new = dot(n,r,r); beta = rr_new/rr; rr = rr_new ---- */
	movq	-80(%rbp), %rdi
	movq	%rdi, %rsi
	movq	-32(%rbp), %rdx
	call	.Ldot
	vmovsd	-104(%rbp), %xmm1
	vmovsd	%xmm0, -104(%rbp)
	vdivsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, -176(%rbp)
	vbroadcastsd -176(%rbp), %ymm15

/* ---- p = r + beta*p ---- */
	movq	-88(%rbp), %rdi		/* p */
	movq	-80(%rbp), %rsi		/* r */
	movq	-32(%rbp), %r8
	xorq	%rax, %rax
	movq	%r8, %r9
	subq	$4, %r9
	cmpq	%r9, %rax
	jg	.L3tail
.L3v:
	vmovupd	(%rdi,%rax,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	(%rsi,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jle	.L3v
.L3tail:
	cmpq	%r8, %rax
	jge	.L3done
.L3s:
	vmovsd	(%rdi,%rax,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	incq	%rax
	cmpq	%r8, %rax
	jl	.L3s
.L3done:
	incq	-168(%rbp)
	jmp	.Lit

.Ldone:
	vmovsd	-104(%rbp), %xmm0
	vzeroupper
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* =====================================================================
 * .Ldot : %rdi = a, %rsi = b, %rdx = n  ->  %xmm0 = sum a[i]*b[i]
 * clobbers rax, rcx, ymm0-ymm7
 * ===================================================================== */
.Ldot:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorq	%rax, %rax
	movq	%rdx, %rcx
	subq	$16, %rcx
	cmpq	%rcx, %rax
	jg	.Ldot4
.Ldot16:
	vmovupd	(%rdi,%rax,8), %ymm4
	vmulpd	(%rsi,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rdi,%rax,8), %ymm5
	vmulpd	32(%rsi,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rdi,%rax,8), %ymm6
	vmulpd	64(%rsi,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%rdi,%rax,8), %ymm7
	vmulpd	96(%rsi,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%rcx, %rax
	jle	.Ldot16
.Ldot4:
	movq	%rdx, %rcx
	subq	$4, %rcx
	cmpq	%rcx, %rax
	jg	.Ldotred
.Ldot4l:
	vmovupd	(%rdi,%rax,8), %ymm4
	vmulpd	(%rsi,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rcx, %rax
	jle	.Ldot4l
.Ldotred:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%rdx, %rax
	jge	.Ldotret
.Ldots:
	vmovsd	(%rdi,%rax,8), %xmm1
	vmulsd	(%rsi,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Ldots
.Ldotret:
	ret

/* =====================================================================
 * .Lapply : v = A*u, with u at -120(%rbp), v at -128(%rbp)
 *
 * Per row (i,j):
 *   pass A: v[k] = 6*u[k] - u[i-1] - u[i+1] - u[j-1] - u[j+1]
 *           (absent neighbours are masked to +0.0, subtracting +0.0
 *            is exact, so the operation order matches the reference)
 *   pass B: v[k] -= u[k-1]; v[k] -= u[k+1]  (where in range)
 * ===================================================================== */
.Lapply:
	movq	-120(%rbp), %rax	/* pu */
	movq	-128(%rbp), %rdx	/* pv */
	vbroadcastsd .Lsix(%rip), %ymm3
	vpcmpeqd %ymm15, %ymm15, %ymm15		/* all ones */
	vxorpd	%ymm14, %ymm14, %ymm14		/* zeros */
	xorq	%r10, %r10		/* i */
.LAi:
	movq	$0, -136(%rbp)
	vmovapd	%ymm14, %ymm4
	testq	%r10, %r10
	jz	.LAi1
	movq	-48(%rbp), %rsi
	negq	%rsi
	movq	%rsi, -136(%rbp)
	vmovapd	%ymm15, %ymm4
.LAi1:
	movq	$0, -144(%rbp)
	vmovapd	%ymm14, %ymm5
	movq	-8(%rbp), %rsi
	decq	%rsi
	cmpq	%rsi, %r10
	jge	.LAi2
	movq	-48(%rbp), %rsi
	movq	%rsi, -144(%rbp)
	vmovapd	%ymm15, %ymm5
.LAi2:
	xorq	%r11, %r11		/* j */
.LAj:
	movq	$0, -152(%rbp)
	vmovapd	%ymm14, %ymm6
	testq	%r11, %r11
	jz	.LAj1
	movq	-40(%rbp), %rsi
	negq	%rsi
	movq	%rsi, -152(%rbp)
	vmovapd	%ymm15, %ymm6
.LAj1:
	movq	$0, -160(%rbp)
	vmovapd	%ymm14, %ymm7
	movq	-16(%rbp), %rsi
	decq	%rsi
	cmpq	%rsi, %r11
	jge	.LAj2
	movq	-40(%rbp), %rsi
	movq	%rsi, -160(%rbp)
	vmovapd	%ymm15, %ymm7
.LAj2:
	/* neighbour row pointers (point at own row when absent) */
	movq	%rax, %rbx
	addq	-136(%rbp), %rbx
	movq	%rax, %r12
	addq	-144(%rbp), %r12
	movq	%rax, %r13
	addq	-152(%rbp), %r13
	movq	%rax, %r14
	addq	-160(%rbp), %r14

	/* ---- pass A ---- */
	movq	-40(%rbp), %r15		/* nzb */
	xorq	%rcx, %rcx
	movq	%r15, %rsi
	subq	$32, %rsi
	cmpq	%rsi, %rcx
	jg	.LApAtail
.LApAv:
	vmovupd	(%rax,%rcx), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rbx,%rcx), %ymm1
	vandpd	%ymm4, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r12,%rcx), %ymm1
	vandpd	%ymm5, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r13,%rcx), %ymm1
	vandpd	%ymm6, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r14,%rcx), %ymm1
	vandpd	%ymm7, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rcx)
	addq	$32, %rcx
	cmpq	%rsi, %rcx
	jle	.LApAv
.LApAtail:
	cmpq	%r15, %rcx
	jge	.LApAdone
.LApAs:
	vmovsd	(%rax,%rcx), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vmovsd	(%rbx,%rcx), %xmm1
	vandpd	%xmm4, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r12,%rcx), %xmm1
	vandpd	%xmm5, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r13,%rcx), %xmm1
	vandpd	%xmm6, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r14,%rcx), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rcx)
	addq	$8, %rcx
	cmpq	%r15, %rcx
	jl	.LApAs
.LApAdone:

	/* ---- pass B : k-direction neighbours ---- */
	movq	-24(%rbp), %rsi		/* nz */
	cmpq	$2, %rsi
	jl	.LAjnext
	movq	-40(%rbp), %r15		/* nzb */
	/* v[0] -= u[1] */
	vmovsd	(%rdx), %xmm0
	vsubsd	8(%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	/* v[nz-1] -= u[nz-2] */
	vmovsd	-8(%rdx,%r15), %xmm0
	vsubsd	-16(%rax,%r15), %xmm0, %xmm0
	vmovsd	%xmm0, -8(%rdx,%r15)
	/* interior k = 1 .. nz-2 */
	movq	$8, %rcx
	movq	%r15, %rsi
	subq	$8, %rsi		/* limit (exclusive) */
	movq	%rsi, %r8
	subq	$32, %r8
	cmpq	%r8, %rcx
	jg	.LApBtail
.LApBv:
	vmovupd	(%rdx,%rcx), %ymm0
	vmovupd	-8(%rax,%rcx), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rax,%rcx), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rcx)
	addq	$32, %rcx
	cmpq	%r8, %rcx
	jle	.LApBv
.LApBtail:
	cmpq	%rsi, %rcx
	jge	.LAjnext
.LApBs:
	vmovsd	(%rdx,%rcx), %xmm0
	vsubsd	-8(%rax,%rcx), %xmm0, %xmm0
	vsubsd	8(%rax,%rcx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rcx)
	addq	$8, %rcx
	cmpq	%rsi, %rcx
	jl	.LApBs

.LAjnext:
	movq	-40(%rbp), %rsi
	addq	%rsi, %rax
	addq	%rsi, %rdx
	incq	%r11
	cmpq	-16(%rbp), %r11
	jl	.LAj
	incq	%r10
	cmpq	-8(%rbp), %r10
	jl	.LAi
	ret

	.size	cg, .-cg
	.section	.note.GNU-stack,"",@progbits
