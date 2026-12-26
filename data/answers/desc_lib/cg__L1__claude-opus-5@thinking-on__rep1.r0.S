/* call-id: 755378 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)                  */

	.text

/* ------------------------------------------------------------------ */
/*  main entry                                                         */
/* ------------------------------------------------------------------ */
	.globl	cg
	.type	cg, @function
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$136, %rsp

/* local frame (rbp relative):
	-48  nx
	-56  ny
	-64  nz
	-72  n      = nx*ny*nz
	-80  nynz   = ny*nz
	-88  b
	-96  x
	-104 r   (work)
	-112 p   (work + n)
	-120 q   (work + 2n)
	-128 iters
	-136 rr
	-144 alpha
	-152 rr_new
*/
	movq	%rdi, -48(%rbp)		/* nx    */
	movq	%rsi, -56(%rbp)		/* ny    */
	movq	%rdx, -64(%rbp)		/* nz    */
	movq	%rcx, -128(%rbp)	/* iters */
	movq	%r8,  -88(%rbp)		/* b     */
	movq	%r9,  -96(%rbp)		/* x     */

	movq	%rsi, %rax
	imulq	%rdx, %rax		/* ny*nz */
	movq	%rax, -80(%rbp)
	imulq	%rdi, %rax		/* n     */
	movq	%rax, -72(%rbp)

	movq	16(%rbp), %r10		/* work */
	movq	%r10, -104(%rbp)	/* r = work      */
	leaq	(%r10,%rax,8), %r11
	movq	%r11, -112(%rbp)	/* p = work + n  */
	leaq	(%r11,%rax,8), %r11
	movq	%r11, -120(%rbp)	/* q = work + 2n */

/* q <- A(x) */
	movq	-96(%rbp), %rdi
	movq	-120(%rbp), %rsi
	call	.Lstencil

/* r <- b - q ; p <- r ; rr <- r.r */
	movq	-88(%rbp), %rdi
	movq	-120(%rbp), %rsi
	movq	-104(%rbp), %rdx
	movq	-112(%rbp), %rcx
	movq	-72(%rbp), %r8
	call	.Linit_r
	vmovsd	%xmm0, -136(%rbp)

/* ---------------- iteration loop ---------------- */
.Lmain_loop:
	cmpq	$0, -128(%rbp)
	jle	.Lmain_done

	/* q <- A(p) */
	movq	-112(%rbp), %rdi
	movq	-120(%rbp), %rsi
	call	.Lstencil

	/* pq = p.q */
	movq	-112(%rbp), %rdi
	movq	-120(%rbp), %rsi
	movq	-72(%rbp), %rdx
	call	.Ldot

	/* alpha = rr / pq */
	vmovsd	-136(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -144(%rbp)

	/* x += alpha*p ; r -= alpha*q ; rr_new = r.r */
	movq	-96(%rbp), %rdi
	movq	-112(%rbp), %rsi
	movq	-104(%rbp), %rdx
	movq	-120(%rbp), %rcx
	movq	-72(%rbp), %r8
	vmovsd	-144(%rbp), %xmm0
	call	.Lupd
	vmovsd	%xmm0, -152(%rbp)

	/* beta = rr_new / rr ; p = r + beta*p */
	vdivsd	-136(%rbp), %xmm0, %xmm0
	movq	-112(%rbp), %rdi
	movq	-104(%rbp), %rsi
	movq	-72(%rbp), %rdx
	call	.Lpupd

	/* rr = rr_new */
	vmovsd	-152(%rbp), %xmm0
	vmovsd	%xmm0, -136(%rbp)

	decq	-128(%rbp)
	jmp	.Lmain_loop

.Lmain_done:
	vmovsd	-136(%rbp), %xmm0
	vzeroupper
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cg, .-cg

/* ------------------------------------------------------------------ */
/*  .Lstencil : out <- A(u)                                            */
/*  rdi = u, rsi = out ; reads nx,ny,nz,nynz from cg's frame           */
/*  clobbers rax,rcx,rdx,rdi,rsi,r8,r9,r10,r11,rbx,r12,r13,r14,r15     */
/*  and ymm0,1,10-15                                                   */
/* ------------------------------------------------------------------ */
.Lstencil:
	vbroadcastsd .Lsix(%rip), %ymm14	/* 6.0 in all lanes  */
	vpcmpeqd %ymm15, %ymm15, %ymm15		/* all ones          */
	movq	%rdi, %r11			/* cur input row     */
	movq	%rsi, %r12			/* cur output row    */
	xorq	%r13, %r13			/* i = 0             */
.Lst_i:
	xorq	%r14, %r14			/* j = 0             */
.Lst_j:
	/* --- neighbour row pointers + masks --- */
	movq	%r11, %r8
	vxorpd	%xmm10, %xmm10, %xmm10
	testq	%r13, %r13
	je	.Lst_nim
	movq	-80(%rbp), %rax
	shlq	$3, %rax
	subq	%rax, %r8
	vmovapd	%ymm15, %ymm10
.Lst_nim:
	movq	%r11, %r9
	vxorpd	%xmm11, %xmm11, %xmm11
	leaq	1(%r13), %rax
	cmpq	-48(%rbp), %rax
	jge	.Lst_nip
	movq	-80(%rbp), %rax
	shlq	$3, %rax
	addq	%rax, %r9
	vmovapd	%ymm15, %ymm11
.Lst_nip:
	movq	%r11, %rbx
	vxorpd	%xmm12, %xmm12, %xmm12
	testq	%r14, %r14
	je	.Lst_njm
	movq	-64(%rbp), %rax
	shlq	$3, %rax
	subq	%rax, %rbx
	vmovapd	%ymm15, %ymm12
.Lst_njm:
	movq	%r11, %r15
	vxorpd	%xmm13, %xmm13, %xmm13
	leaq	1(%r14), %rax
	cmpq	-56(%rbp), %rax
	jge	.Lst_njp
	movq	-64(%rbp), %rax
	shlq	$3, %rax
	addq	%rax, %r15
	vmovapd	%ymm15, %ymm13
.Lst_njp:

	/* ---------------- k = 0 ---------------- */
	vmovsd	(%r8), %xmm0
	vandpd	%xmm10, %xmm0, %xmm0
	vmovsd	(%r9), %xmm1
	vandpd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rbx), %xmm1
	vandpd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r15), %xmm1
	vandpd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	$1, -64(%rbp)
	jle	.Lst_k0s
	vaddsd	8(%r11), %xmm0, %xmm0
.Lst_k0s:
	vmovsd	(%r11), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12)

	/* ------------- k = 1 .. nz-2 ------------- */
	movq	-64(%rbp), %rdx
	subq	$2, %rdx			/* L = nz-2 */
	jle	.Lst_last
	movq	$1, %rcx
	cmpq	$4, %rdx
	jl	.Lst_ms
.Lst_mv:
	vmovupd	(%r8,%rcx,8), %ymm0
	vandpd	%ymm10, %ymm0, %ymm0
	vmovupd	(%r9,%rcx,8), %ymm1
	vandpd	%ymm11, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rbx,%rcx,8), %ymm1
	vandpd	%ymm12, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r15,%rcx,8), %ymm1
	vandpd	%ymm13, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	-8(%r11,%rcx,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r11,%rcx,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r11,%rcx,8), %ymm1
	vmulpd	%ymm14, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rcx,8)
	addq	$4, %rcx
	subq	$4, %rdx
	cmpq	$4, %rdx
	jge	.Lst_mv
.Lst_ms:
	testq	%rdx, %rdx
	jle	.Lst_last
.Lst_msl:
	vmovsd	(%r8,%rcx,8), %xmm0
	vandpd	%xmm10, %xmm0, %xmm0
	vmovsd	(%r9,%rcx,8), %xmm1
	vandpd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rbx,%rcx,8), %xmm1
	vandpd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r15,%rcx,8), %xmm1
	vandpd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	-8(%r11,%rcx,8), %xmm0, %xmm0
	vaddsd	8(%r11,%rcx,8), %xmm0, %xmm0
	vmovsd	(%r11,%rcx,8), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rcx,8)
	incq	%rcx
	decq	%rdx
	jnz	.Lst_msl

	/* ------------- k = nz-1 ------------- */
.Lst_last:
	cmpq	$1, -64(%rbp)
	jle	.Lst_rowdone
	movq	-64(%rbp), %rcx
	decq	%rcx
	vmovsd	(%r8,%rcx,8), %xmm0
	vandpd	%xmm10, %xmm0, %xmm0
	vmovsd	(%r9,%rcx,8), %xmm1
	vandpd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rbx,%rcx,8), %xmm1
	vandpd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r15,%rcx,8), %xmm1
	vandpd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	-8(%r11,%rcx,8), %xmm0, %xmm0
	vmovsd	(%r11,%rcx,8), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rcx,8)

.Lst_rowdone:
	movq	-64(%rbp), %rax
	shlq	$3, %rax
	addq	%rax, %r11
	addq	%rax, %r12
	incq	%r14
	cmpq	-56(%rbp), %r14
	jl	.Lst_j
	incq	%r13
	cmpq	-48(%rbp), %r13
	jl	.Lst_i
	ret

/* ------------------------------------------------------------------ */
/*  .Linit_r : r = b - q, p = r, return r.r                            */
/*  rdi=b rsi=q rdx=r rcx=p r8=n  -> xmm0                              */
/* ------------------------------------------------------------------ */
.Linit_r:
	vxorpd	%xmm3, %xmm3, %xmm3
	xorq	%rax, %rax
	movq	%r8, %r9
	subq	$4, %r9
	js	.Lir_red
.Lir_v:
	vmovupd	(%rdi,%rax,8), %ymm0
	vsubpd	(%rsi,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)
	vmovupd	%ymm0, (%rcx,%rax,8)
	vmulpd	%ymm0, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	addq	$4, %rax
	subq	$4, %r9
	jns	.Lir_v
.Lir_red:
	vextractf128 $1, %ymm3, %xmm0
	vaddpd	%xmm3, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
.Lir_t:
	cmpq	%r8, %rax
	jge	.Lir_d
	vmovsd	(%rdi,%rax,8), %xmm1
	vsubsd	(%rsi,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	vmovsd	%xmm1, (%rcx,%rax,8)
	vmulsd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	jmp	.Lir_t
.Lir_d:
	ret

/* ------------------------------------------------------------------ */
/*  .Ldot : rdi=a rsi=b rdx=n -> xmm0 = a.b                            */
/* ------------------------------------------------------------------ */
.Ldot:
	vxorpd	%xmm2, %xmm2, %xmm2
	xorq	%rax, %rax
	movq	%rdx, %rcx
	subq	$4, %rcx
	js	.Ldot_red
.Ldot_v:
	vmovupd	(%rdi,%rax,8), %ymm1
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	$4, %rax
	subq	$4, %rcx
	jns	.Ldot_v
.Ldot_red:
	vextractf128 $1, %ymm2, %xmm0
	vaddpd	%xmm2, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
.Ldot_t:
	cmpq	%rdx, %rax
	jge	.Ldot_d
	vmovsd	(%rdi,%rax,8), %xmm1
	vmulsd	(%rsi,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_t
.Ldot_d:
	ret

/* ------------------------------------------------------------------ */
/*  .Lupd : x += a*p ; r -= a*q ; return r.r                           */
/*  rdi=x rsi=p rdx=r rcx=q r8=n xmm0=alpha -> xmm0                    */
/* ------------------------------------------------------------------ */
.Lupd:
	vbroadcastsd %xmm0, %ymm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorq	%rax, %rax
	movq	%r8, %r9
	subq	$4, %r9
	js	.Lup_red
.Lup_v:
	vmovupd	(%rsi,%rax,8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%rdi,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	vmovupd	(%rcx,%rax,8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	addq	$4, %rax
	subq	$4, %r9
	jns	.Lup_v
.Lup_red:
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm3, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
.Lup_t:
	cmpq	%r8, %rax
	jge	.Lup_d
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4
	incq	%rax
	jmp	.Lup_t
.Lup_d:
	vmovapd	%xmm4, %xmm0
	ret

/* ------------------------------------------------------------------ */
/*  .Lpupd : p = r + beta*p                                            */
/*  rdi=p rsi=r rdx=n xmm0=beta                                        */
/* ------------------------------------------------------------------ */
.Lpupd:
	vbroadcastsd %xmm0, %ymm2
	xorq	%rax, %rax
	movq	%rdx, %r9
	subq	$4, %r9
	js	.Lpu_t
.Lpu_v:
	vmovupd	(%rdi,%rax,8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%rsi,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	addq	$4, %rax
	subq	$4, %r9
	jns	.Lpu_v
.Lpu_t:
	cmpq	%rdx, %rax
	jge	.Lpu_d
	vmovsd	(%rdi,%rax,8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lpu_t
.Lpu_d:
	ret

/* ------------------------------------------------------------------ */
	.section .rodata
	.align	8
.Lsix:
	.quad	0x4018000000000000	/* 6.0 */

	.section .note.GNU-stack,"",@progbits
