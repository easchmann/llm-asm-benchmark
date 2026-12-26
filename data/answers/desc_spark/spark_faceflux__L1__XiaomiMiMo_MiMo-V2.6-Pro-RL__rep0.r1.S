/*  spark_faceflux - WENO face flux routine, x86-64 SysV

    void spark_faceflux(long n, const double *q, const long *shock,
                        long hybrid, double tiny, double smalldens,
                        double smallpres, double cvisc, double *flux)

    q     : cells -4..n+3, 7 doubles/cell (rho,u,v,w,p,gamma,re)
    shock : n+2 longs, shock[i+1] for cell i
    flux  : 5*(n+1) doubles (mass, x-mom, y-mom, z-mom, energy)

  Stack frame (640 bytes):
    0..55    right[c]  (7 doubles)
    64..120  left[c]   (7 doubles)   -> R state of the current face
    128..183 right[c-1](saved)       -> L state of the current face
    192 tiny, 200 smalldens, 208 smallpres, 216 cvisc, 464 = 13/12
    224 U_L, 264 U_R, 304 F_L, 344 F_R, 384 F_out, 424 U*
    472 SL, 480 SR, 488 qs, 496 ps, 504 S, 512 d
*/
	.text

	.macro	MKSTATE RHO,UU,VV,WW,PP,RE,U0,U1,U2,U3,U4,F0,F1,F2,F3,F4
	movsd	\RHO(%rsp), %xmm0
	movsd	\UU(%rsp), %xmm1
	movsd	\VV(%rsp), %xmm2
	movsd	\WW(%rsp), %xmm3
	movsd	\PP(%rsp), %xmm4
	movsd	\RE(%rsp), %xmm5
	movsd	%xmm0, \U0(%rsp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, \U1(%rsp)
	movsd	%xmm6, \F0(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, \U2(%rsp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, \U3(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm4, %xmm7
	movsd	%xmm7, \F1(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, \F2(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, \F3(%rsp)
	movapd	%xmm1, %xmm7
	mulsd	%xmm7, %xmm7
	movapd	%xmm2, %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm7
	movapd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm7
	movapd	%xmm0, %xmm9
	mulsd	.Lc05(%rip), %xmm9
	mulsd	%xmm7, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, \U4(%rsp)
	addsd	%xmm4, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, \F4(%rsp)
	.endm

	.globl	spark_faceflux
	.type	spark_faceflux, @function
	.p2align 4
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$640, %rsp

	movq	%rdi, %r12		/* n */
	leaq	56(%rsi), %r13		/* base of cell (c-2) for c = -1 */
	leaq	-8(%rdx), %r14		/* &shock[c] pointer, advanced per cell */
	leaq	-40(%r8), %r15		/* &flux[5*f], f = -1 initially */
	movq	%rcx, %rbp		/* hybrid */

	movsd	%xmm0, 192(%rsp)	/* tiny */
	movsd	%xmm1, 200(%rsp)	/* smalldens */
	movsd	%xmm2, 208(%rsp)	/* smallpres */
	movsd	%xmm3, 216(%rsp)	/* cvisc */

	movsd	.Lc13(%rip), %xmm0	/* exact 13/12 */
	divsd	.Lc12(%rip), %xmm0
	movsd	%xmm0, 464(%rsp)

	leaq	2(%r12), %r12		/* n+2 iterations: c = -1..n */
	xorl	%edi, %edi		/* 0 = do not output (first pass) */

	.p2align 4
.Lmain:
	/* ---------- 1. flattening coefficient (cell c) ---------- */
	movsd	.Labs(%rip), %xmm15
	movsd	.Lc1(%rip), %xmm14	/* m = 1 */
	leaq	56(%r13), %rbx		/* cell j = c-1 */
	movl	$3, %edx
.Lflat:
	movsd	32(%rbx), %xmm0		/* p[j] */
	movsd	40(%rbx), %xmm1		/* gamma[j] */
	movsd	88(%rbx), %xmm2		/* p[j+1] */
	subsd	-24(%rbx), %xmm2	/* - p[j-1] */
	andpd	%xmm15, %xmm2		/* d1 */
	movsd	144(%rbx), %xmm3	/* p[j+2] */
	subsd	-80(%rbx), %xmm3	/* - p[j-2] */
	andpd	%xmm15, %xmm3		/* d2 */
	movsd	.Lc1e99(%rip), %xmm4
	maxsd	%xmm4, %xmm3		/* max(d2,1e-99) */
	movapd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6		/* beta */
	mulsd	%xmm0, %xmm1		/* gamma[j]*p[j] */
	movapd	%xmm2, %xmm7
	divsd	%xmm1, %xmm7		/* z */
	movsd	.Lc085(%rip), %xmm8
	subsd	%xmm6, %xmm8		/* 0.85-beta */
	movsd	.Lc085(%rip), %xmm9
	subsd	.Lc075(%rip), %xmm9	/* 0.85-0.75 */
	divsd	%xmm9, %xmm8
	movsd	.Lc1(%rip), %xmm10
	minsd	%xmm10, %xmm8
	pxor	%xmm11, %xmm11
	maxsd	%xmm11, %xmm8		/* g */
	movsd	64(%rbx), %xmm12	/* u[j+1] */
	ucomisd	-48(%rbx), %xmm12	/* cmp u[j+1] ? u[j-1] */
	jae	.Lfl_g1
	movsd	.Lc075(%rip), %xmm13
	subsd	%xmm7, %xmm13		/* 0.75-z */
	movsd	.Lc075(%rip), %xmm4
	subsd	.Lc025(%rip), %xmm4	/* 0.5 */
	divsd	%xmm4, %xmm13
	minsd	%xmm10, %xmm13
	maxsd	%xmm11, %xmm13
	maxsd	%xmm13, %xmm8
	jmp	.Lfl_done
.Lfl_g1:
	movsd	.Lc1(%rip), %xmm8
.Lfl_done:
	minsd	%xmm8, %xmm14		/* m = min(m,g) */
	addq	$56, %rbx
	decl	%edx
	jnz	.Lflat

	/* ---------- 2. face states, variables k = 0..6 ---------- */
	xorl	%ecx, %ecx
.Lkloop:
	movsd	(%r13,%rcx,8), %xmm0	/* s0 */
	movsd	56(%r13,%rcx,8), %xmm1	/* s1 */
	movsd	112(%r13,%rcx,8), %xmm2	/* s2 */
	movsd	168(%r13,%rcx,8), %xmm3	/* s3 */
	movsd	224(%r13,%rcx,8), %xmm4	/* s4 */

	/* b1 -> xmm5 */
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6		/* 2*s1 */
	movapd	%xmm0, %xmm7
	subsd	%xmm6, %xmm7		/* s0-2*s1 */
	addsd	%xmm2, %xmm7		/* t1 */
	mulsd	%xmm7, %xmm7
	mulsd	464(%rsp), %xmm7	/* (13/12)t1^2 */
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm6		/* 4*s1 */
	movapd	%xmm0, %xmm8
	subsd	%xmm6, %xmm8		/* s0-4*s1 */
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm2, %xmm6		/* 3*s2 */
	addsd	%xmm6, %xmm8		/* q1 */
	mulsd	%xmm8, %xmm8
	mulsd	.Lc025(%rip), %xmm8
	addsd	%xmm8, %xmm7		/* b1 */
	movapd	%xmm7, %xmm5

	/* b2 -> xmm6 */
	movapd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7		/* 2*s2 */
	movapd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8		/* s1-2*s2 */
	addsd	%xmm3, %xmm8		/* t2 */
	mulsd	%xmm8, %xmm8
	mulsd	464(%rsp), %xmm8
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7		/* s1-s3 */
	mulsd	%xmm7, %xmm7
	mulsd	.Lc025(%rip), %xmm7
	addsd	%xmm7, %xmm8		/* b2 */
	movapd	%xmm8, %xmm6

	/* b3 -> xmm7 */
	movapd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8		/* 2*s3 */
	movapd	%xmm2, %xmm7
	subsd	%xmm8, %xmm7		/* s2-2*s3 */
	addsd	%xmm4, %xmm7		/* t3 */
	mulsd	%xmm7, %xmm7
	mulsd	464(%rsp), %xmm7
	movapd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm8		/* 4*s3 */
	movapd	%xmm2, %xmm9
	addsd	%xmm9, %xmm9
	addsd	%xmm2, %xmm9		/* 3*s2 */
	subsd	%xmm8, %xmm9		/* 3*s2-4*s3 */
	addsd	%xmm4, %xmm9		/* q3 */
	mulsd	%xmm9, %xmm9
	mulsd	.Lc025(%rip), %xmm9
	addsd	%xmm9, %xmm7		/* b3 */

	/* tau = |b1-b3| */
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	movsd	.Labs(%rip), %xmm12
	andpd	%xmm12, %xmm8		/* tau */

	/* c1,c2,c3 -> xmm9,xmm10,xmm11 */
	movapd	%xmm5, %xmm12
	addsd	.Lc1e36(%rip), %xmm12
	movapd	%xmm8, %xmm9
	divsd	%xmm12, %xmm9
	addsd	.Lc1(%rip), %xmm9	/* c1 */
	movapd	%xmm6, %xmm12
	addsd	.Lc1e36(%rip), %xmm12
	movapd	%xmm8, %xmm10
	divsd	%xmm12, %xmm10
	addsd	.Lc1(%rip), %xmm10	/* c2 */
	addsd	.Lc1e36(%rip), %xmm7
	divsd	%xmm7, %xmm8
	addsd	.Lc1(%rip), %xmm8
	movapd	%xmm8, %xmm11		/* c3 */

	/* right weights sum -> xmm12, left sum -> xmm13 */
	movapd	%xmm9, %xmm12
	mulsd	.Lc01(%rip), %xmm12
	movapd	%xmm10, %xmm8
	mulsd	.Lc06(%rip), %xmm8
	addsd	%xmm8, %xmm12
	movapd	%xmm11, %xmm8
	mulsd	.Lc03(%rip), %xmm8
	addsd	%xmm8, %xmm12
	movapd	%xmm9, %xmm13
	mulsd	.Lc03(%rip), %xmm13
	movapd	%xmm10, %xmm8
	mulsd	.Lc06(%rip), %xmm8
	addsd	%xmm8, %xmm13
	movapd	%xmm11, %xmm8
	mulsd	.Lc01(%rip), %xmm8
	addsd	%xmm8, %xmm13

	/* right state -> xmm15 */
	movapd	%xmm9, %xmm8
	mulsd	.Lc01(%rip), %xmm8
	divsd	%xmm12, %xmm8		/* w1 */
	movapd	%xmm0, %xmm7
	addsd	%xmm7, %xmm7		/* 2*s0 */
	movapd	%xmm1, %xmm6
	mulsd	.Lc7(%rip), %xmm6	/* 7*s1 */
	subsd	%xmm6, %xmm7		/* 2*s0-7*s1 */
	movapd	%xmm2, %xmm6
	mulsd	.Lc11(%rip), %xmm6	/* 11*s2 */
	addsd	%xmm6, %xmm7		/* N1 */
	mulsd	%xmm8, %xmm7
	divsd	.Lc6(%rip), %xmm7
	movapd	%xmm7, %xmm15		/* acc */

	movapd	%xmm10, %xmm8
	mulsd	.Lc06(%rip), %xmm8
	divsd	%xmm12, %xmm8		/* w2 */
	movapd	%xmm1, %xmm7
	mulsd	.Lm1(%rip), %xmm7	/* -s1 */
	movapd	%xmm2, %xmm6
	mulsd	.Lc5(%rip), %xmm6	/* 5*s2 */
	addsd	%xmm6, %xmm7		/* -s1+5*s2 */
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6		/* 2*s3 */
	addsd	%xmm6, %xmm7		/* N2 */
	mulsd	%xmm8, %xmm7
	divsd	.Lc6(%rip), %xmm7
	addsd	%xmm7, %xmm15

	movapd	%xmm11, %xmm8
	mulsd	.Lc03(%rip), %xmm8
	divsd	%xmm12, %xmm8		/* w3 */
	movapd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7		/* 2*s2 */
	movapd	%xmm3, %xmm6
	mulsd	.Lc5(%rip), %xmm6	/* 5*s3 */
	addsd	%xmm6, %xmm7
	subsd	%xmm4, %xmm7		/* N3 */
	mulsd	%xmm8, %xmm7
	divsd	.Lc6(%rip), %xmm7
	addsd	%xmm7, %xmm15

	/* left state -> xmm5 */
	movapd	%xmm9, %xmm8
	mulsd	.Lc03(%rip), %xmm8
	divsd	%xmm13, %xmm8		/* w1' */
	movapd	%xmm0, %xmm7
	mulsd	.Lm1(%rip), %xmm7	/* -s0 */
	movapd	%xmm1, %xmm6
	mulsd	.Lc5(%rip), %xmm6	/* 5*s1 */
	addsd	%xmm6, %xmm7
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6		/* 2*s2 */
	addsd	%xmm6, %xmm7		/* N1' */
	mulsd	%xmm8, %xmm7
	divsd	.Lc6(%rip), %xmm7
	movapd	%xmm7, %xmm5		/* acc */

	movapd	%xmm10, %xmm8
	mulsd	.Lc06(%rip), %xmm8
	divsd	%xmm13, %xmm8		/* w2' */
	movapd	%xmm1, %xmm7
	addsd	%xmm7, %xmm7		/* 2*s1 */
	movapd	%xmm2, %xmm6
	mulsd	.Lc5(%rip), %xmm6	/* 5*s2 */
	addsd	%xmm6, %xmm7
	subsd	%xmm3, %xmm7		/* N2' */
	mulsd	%xmm8, %xmm7
	divsd	.Lc6(%rip), %xmm7
	addsd	%xmm7, %xmm5

	movapd	%xmm11, %xmm8
	mulsd	.Lc01(%rip), %xmm8
	divsd	%xmm13, %xmm8		/* w3' */
	movapd	%xmm2, %xmm7
	mulsd	.Lc11(%rip), %xmm7	/* 11*s2 */
	movapd	%xmm3, %xmm6
	mulsd	.Lc7(%rip), %xmm6	/* 7*s3 */
	subsd	%xmm6, %xmm7
	movapd	%xmm4, %xmm6
	addsd	%xmm6, %xmm6		/* 2*s4 */
	addsd	%xmm6, %xmm7		/* N3' */
	mulsd	%xmm8, %xmm7
	divsd	.Lc6(%rip), %xmm7
	addsd	%xmm7, %xmm5

	/* flattening blend and monotonicity */
	movsd	.Lc1(%rip), %xmm6
	subsd	%xmm14, %xmm6		/* 1 - flat */
	mulsd	%xmm2, %xmm6		/* (1-flat)*s2 */
	movapd	%xmm14, %xmm7
	mulsd	%xmm15, %xmm7		/* flat*r */
	addsd	%xmm6, %xmm7		/* r */
	movapd	%xmm14, %xmm8
	mulsd	%xmm5, %xmm8		/* flat*l */
	addsd	%xmm6, %xmm8		/* l */

	movapd	%xmm7, %xmm9
	subsd	%xmm2, %xmm9		/* r-s2 */
	movapd	%xmm2, %xmm10
	subsd	%xmm8, %xmm10		/* s2-l */
	mulsd	%xmm10, %xmm9		/* (r-s2)*(s2-l) */
	pxor	%xmm10, %xmm10
	ucomisd	%xmm10, %xmm9		/* product ? 0 */
	ja	.Lmono_ok
	movapd	%xmm2, %xmm7
	movapd	%xmm2, %xmm8
.Lmono_ok:
	movsd	%xmm7, (%rsp,%rcx,8)		/* right[c][k] */
	movsd	%xmm8, 64(%rsp,%rcx,8)		/* left[c][k] */
	incl	%ecx
	cmpl	$7, %ecx
	jl	.Lkloop

	/* floor for rho and p */
	movsd	(%rsp), %xmm0
	maxsd	200(%rsp), %xmm0
	movsd	%xmm0, (%rsp)
	movsd	64(%rsp), %xmm0
	maxsd	200(%rsp), %xmm0
	movsd	%xmm0, 64(%rsp)
	movsd	32(%rsp), %xmm0
	maxsd	208(%rsp), %xmm0
	movsd	%xmm0, 32(%rsp)
	movsd	96(%rsp), %xmm0
	maxsd	208(%rsp), %xmm0
	movsd	%xmm0, 96(%rsp)

	testl	%edi, %edi
	je	.Lcopy_rp		/* c = -1: no face flux */

	/* ---------- 3. Riemann flux for face f ---------- */
	pxor	%xmm9, %xmm9
	movsd	128(%rsp), %xmm0	/* rhoL */
	ucomisd	%xmm9, %xmm0
	jbe	.Lck2
	ucomisd	192(%rsp), %xmm0	/* ? tiny */
	jb	.Lzeroflux
.Lck2:
	movsd	64(%rsp), %xmm0		/* rhoR */
	ucomisd	%xmm9, %xmm0
	jbe	.Lck3
	ucomisd	192(%rsp), %xmm0
	jb	.Lzeroflux
.Lck3:
	movsd	160(%rsp), %xmm0	/* pL */
	ucomisd	%xmm9, %xmm0
	jbe	.Lck4
	ucomisd	192(%rsp), %xmm0
	jb	.Lzeroflux
.Lck4:
	movsd	96(%rsp), %xmm0		/* pR */
	ucomisd	%xmm9, %xmm0
	jbe	.Lckdone
	ucomisd	192(%rsp), %xmm0
	jb	.Lzeroflux
.Lckdone:

	movsd	168(%rsp), %xmm0	/* gammaL */
	mulsd	160(%rsp), %xmm0
	divsd	128(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0		/* cL */
	movsd	104(%rsp), %xmm1	/* gammaR */
	mulsd	96(%rsp), %xmm1
	divsd	64(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1		/* cR */
	movsd	136(%rsp), %xmm2	/* uL */
	subsd	%xmm0, %xmm2
	movsd	72(%rsp), %xmm3		/* uR */
	subsd	%xmm1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	%xmm2, 472(%rsp)	/* SL */
	movsd	136(%rsp), %xmm2
	addsd	%xmm0, %xmm2
	movsd	72(%rsp), %xmm3
	addsd	%xmm1, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm2, 480(%rsp)	/* SR */

	MKSTATE	128,136,144,152,160,176,224,232,240,248,256,304,312,320,328,336
	MKSTATE	64,72,80,88,96,112,264,272,280,288,296,344,352,360,368,376

	testq	%rbp, %rbp
	jz	.Lnot_hybrid
	cmpq	$0, (%r14)		/* shock of cell f-1 */
	jne	.Lhll
	cmpq	$0, 8(%r14)		/* shock of cell f */
	jne	.Lhll
.Lnot_hybrid:
	pxor	%xmm9, %xmm9
	movsd	472(%rsp), %xmm0
	ucomisd	%xmm9, %xmm0		/* SL ? 0 */
	jae	.LuseFL
	jmp	.Lstar

.Lhll:
	pxor	%xmm9, %xmm9
	movsd	472(%rsp), %xmm0
	ucomisd	%xmm9, %xmm0
	ja	.LuseFL			/* SL > 0 */
	movsd	480(%rsp), %xmm0
	ucomisd	%xmm9, %xmm0
	jb	.LuseFR			/* SR < 0 */
	movsd	480(%rsp), %xmm1
	subsd	472(%rsp), %xmm1
	movsd	%xmm1, 512(%rsp)	/* SR-SL */
	movsd	480(%rsp), %xmm2
	mulsd	472(%rsp), %xmm2
	movsd	%xmm2, 520(%rsp)	/* SR*SL */
	xorl	%ecx, %ecx
.Lhllc:
	movsd	304(%rsp,%rcx,8), %xmm0
	mulsd	480(%rsp), %xmm0	/* SR*FL */
	movsd	344(%rsp,%rcx,8), %xmm1
	mulsd	472(%rsp), %xmm1	/* SL*FR */
	subsd	%xmm1, %xmm0
	movsd	264(%rsp,%rcx,8), %xmm1
	subsd	224(%rsp,%rcx,8), %xmm1	/* UR-UL */
	mulsd	520(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	512(%rsp), %xmm0
	movsd	%xmm0, 384(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jl	.Lhllc
	jmp	.Lav

.Lstar:
	movsd	480(%rsp), %xmm0	/* SR */
	subsd	72(%rsp), %xmm0		/* SR-uR */
	movsd	472(%rsp), %xmm1	/* SL */
	subsd	136(%rsp), %xmm1	/* SL-uL */
	movsd	%xmm0, 528(%rsp)
	movsd	%xmm1, 536(%rsp)
	movsd	64(%rsp), %xmm2		/* rhoR=uR*(SR-uR) */
	mulsd	72(%rsp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	128(%rsp), %xmm3
	mulsd	136(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	subsd	%xmm3, %xmm2
	addsd	160(%rsp), %xmm2	/* +pL */
	subsd	96(%rsp), %xmm2		/* -pR */
	movsd	64(%rsp), %xmm3		/* rhoR*(SR-uR) */
	mulsd	528(%rsp), %xmm3
	movsd	128(%rsp), %xmm4	/* rhoL*(SL-uL) */
	mulsd	536(%rsp), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm2		/* qs */
	movsd	%xmm2, 488(%rsp)
	movsd	128(%rsp), %xmm3
	mulsd	536(%rsp), %xmm3	/* rhoL*(SL-uL) */
	movsd	%xmm2, %xmm4
	subsd	136(%rsp), %xmm4	/* qs-uL */
	mulsd	%xmm4, %xmm3
	addsd	160(%rsp), %xmm3	/* + pL */
	movsd	%xmm3, 496(%rsp)	/* ps */

	pxor	%xmm9, %xmm9
	movsd	488(%rsp), %xmm0
	ucomisd	%xmm9, %xmm0		/* qs ? 0 */
	jae	.LKleft
	movsd	480(%rsp), %xmm0
	ucomisd	%xmm9, %xmm0
	jae	.LKright
	jmp	.LuseFR

.LKleft:
	leaq	128(%rsp), %r10
	leaq	224(%rsp), %r8
	leaq	304(%rsp), %r9
	movsd	472(%rsp), %xmm10
	jmp	.Lstarc
.LKright:
	leaq	64(%rsp), %r10
	leaq	264(%rsp), %r8
	leaq	344(%rsp), %r9
	movsd	480(%rsp), %xmm10
.Lstarc:
	movsd	%xmm10, 504(%rsp)	/* S */
	movsd	%xmm10, %xmm0
	subsd	488(%rsp), %xmm0	/* d = S-qs */
	movsd	%xmm0, 512(%rsp)
	movsd	504(%rsp), %xmm1
	subsd	8(%r10), %xmm1		/* S-uK */
	movsd	%xmm1, 528(%rsp)
	movsd	(%r10), %xmm0		/* rhoK*(S-uK)/d */
	mulsd	528(%rsp), %xmm0
	divsd	512(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)	/* Us0 */
	mulsd	488(%rsp), %xmm0	/* *qs */
	movsd	%xmm0, 432(%rsp)
	movsd	(%r10), %xmm0
	mulsd	16(%r10), %xmm0		/* rhoK*vK */
	mulsd	528(%rsp), %xmm0
	divsd	512(%rsp), %xmm0
	movsd	%xmm0, 440(%rsp)
	movsd	(%r10), %xmm0
	mulsd	24(%r10), %xmm0		/* rhoK*wK */
	mulsd	528(%rsp), %xmm0
	divsd	512(%rsp), %xmm0
	movsd	%xmm0, 448(%rsp)
	movsd	32(%r8), %xmm0		/* E_K */
	mulsd	528(%rsp), %xmm0
	divsd	512(%rsp), %xmm0
	movsd	496(%rsp), %xmm1	/* ps*qs */
	mulsd	488(%rsp), %xmm1
	movsd	32(%r10), %xmm2		/* pK*uK */
	mulsd	8(%r10), %xmm2
	subsd	%xmm2, %xmm1
	divsd	512(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 456(%rsp)
	xorl	%ecx, %ecx
.Lstarc2:
	movsd	(%r9,%rcx,8), %xmm0
	movsd	424(%rsp,%rcx,8), %xmm1
	subsd	(%r8,%rcx,8), %xmm1	/* Us-U_K */
	mulsd	504(%rsp), %xmm1	/* S*(...) */
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 384(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jl	.Lstarc2
	jmp	.Lav

.LuseFL:
	xorl	%ecx, %ecx
.LuseFLc:
	movsd	304(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, 384(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jl	.LuseFLc
	jmp	.Lav

.LuseFR:
	xorl	%ecx, %ecx
.LuseFRc:
	movsd	344(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, 384(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jl	.LuseFRc
	jmp	.Lav

.Lzeroflux:
	xorl	%ecx, %ecx
.Lzero_c:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, 384(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jl	.Lzero_c

	/* ---------- 4. artificial viscosity ---------- */
.Lav:
	movsd	216(%rsp), %xmm15	/* cvisc */
	movsd	64(%r13), %xmm0		/* u_A */
	subsd	120(%r13), %xmm0	/* - u_B */
	pxor	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0		/* max(.,0) */
	mulsd	%xmm0, %xmm15		/* nu */

	movsd	56(%r13), %xmm0		/* rho_A */
	subsd	112(%r13), %xmm0	/* - rho_B */
	mulsd	%xmm15, %xmm0
	addsd	384(%rsp), %xmm0
	movsd	%xmm0, 384(%rsp)

	movsd	56(%r13), %xmm0
	mulsd	64(%r13), %xmm0		/* rho_A*u_A */
	movsd	112(%r13), %xmm1
	mulsd	120(%r13), %xmm1	/* rho_B*u_B */
	subsd	%xmm1, %xmm0
	mulsd	%xmm15, %xmm0
	addsd	392(%rsp), %xmm0
	movsd	%xmm0, 392(%rsp)

	movsd	56(%r13), %xmm0
	mulsd	72(%r13), %xmm0		/* rho_A*v_A */
	movsd	112(%r13), %xmm1
	mulsd	128(%r13), %xmm1	/* rho_B*v_B */
	subsd	%xmm1, %xmm0
	mulsd	%xmm15, %xmm0
	addsd	400(%rsp), %xmm0
	movsd	%xmm0, 400(%rsp)

	movsd	56(%r13), %xmm0
	mulsd	80(%r13), %xmm0		/* rho_A*w_A */
	movsd	112(%r13), %xmm1
	mulsd	136(%r13), %xmm1	/* rho_B*w_B */
	subsd	%xmm1, %xmm0
	mulsd	%xmm15, %xmm0
	addsd	408(%rsp), %xmm0
	movsd	%xmm0, 408(%rsp)

	movsd	64(%r13), %xmm0		/* uA^2 */
	mulsd	%xmm0, %xmm0
	movsd	72(%r13), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	80(%r13), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	56(%r13), %xmm1		/* rhoA*0.5 */
	mulsd	.Lc05(%rip), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	104(%r13), %xmm1	/* + re_A */
	movsd	120(%r13), %xmm2	/* uB^2 */
	mulsd	%xmm2, %xmm2
	movsd	128(%r13), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	136(%r13), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	112(%r13), %xmm3	/* rhoB*0.5 */
	mulsd	.Lc05(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	160(%r13), %xmm3	/* + re_B */
	subsd	%xmm3, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	416(%rsp), %xmm1
	movsd	%xmm1, 416(%rsp)

	/* store flux of face f */
	xorl	%ecx, %ecx
.Loutc:
	movsd	384(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, (%r15,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jl	.Loutc

	/* advance: right[c] -> L state of the next face */
.Lcopy_rp:
	xorl	%ecx, %ecx
.Lcprp:
	movsd	(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, 128(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$7, %ecx
	jl	.Lcprp

	addq	$56, %r13
	addq	$8, %r14
	addq	$40, %r15
	movl	$1, %edi
	decq	%r12
	jnz	.Lmain

	addq	$640, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.align 8
.Lc1:	.double 1.0
.Lc2:	.double 2.0
.Lc5:	.double 5.0
.Lc6:	.double 6.0
.Lc7:	.double 7.0
.Lc11:	.double 11.0
.Lc12:	.double 12.0
.Lc13:	.double 13.0
.Lc01:	.double 0.1
.Lc03:	.double 0.3
.Lc05:	.double 0.5
.Lc06:	.double 0.6
.Lc025:	.double 0.25
.Lc075:	.double 0.75
.Lc085:	.double 0.85
.Lc1e36:.double 1e-36
.Lc1e99:.double 1e-99
.Lm1:	.double -1.0
	.align 16
.Labs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
