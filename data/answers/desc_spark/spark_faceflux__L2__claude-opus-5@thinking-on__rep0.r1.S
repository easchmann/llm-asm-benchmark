/*  spark_faceflux : WENO5-Z reconstruction + HLLC / hybrid-HLL Riemann flux
 *
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  SysV: rdi=n  rsi=q  rdx=shock  rcx=hybrid
 *        xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 *        r8=flux
 */

	.text

/* ------------------------------------------------------------------ */
/* stack slot offsets (relative to %rbp)                              */
/* ------------------------------------------------------------------ */
	.set oPREVP,  -128         /* 7 doubles : Q+ of cell C-1 */
	.set oCURM,   -192         /* 7 doubles : Q- of cell C   */
	.set oCURP,   -256         /* 7 doubles : Q+ of cell C   */
	.set oTINY,   -264
	.set oSMALLD, -272
	.set oSMALLP, -280
	.set oCVISC,  -288
	.set oHYBRID, -296
	.set oFT0,    -304
	.set oFT1,    -312
	.set oFT2,    -320
	.set oFLAT,   -328
	.set oFL,     -384         /* 5 doubles each */
	.set oFR,     -424
	.set oUL,     -464
	.set oUR,     -504
	.set oUSL,    -544
	.set oUSR,    -584
	.set oOUT,    -624
	.set oSL,     -632
	.set oSR,     -640
	.set oQSTAR,  -648
	.set oPSTAR,  -656
	.set oNL,     -664
	.set oNR,     -672
	.set oDL,     -680
	.set oDR,     -688
	.set oEL,     -696
	.set oER,     -704
	.set oCLV,    -712
	.set oCRV,    -720

/* ------------------------------------------------------------------ */
/*  f~_j :  %rax = &q[cell j][0]   ->  result in %xmm0                */
/* ------------------------------------------------------------------ */
	.macro FTILDE
	vmovsd	88(%rax), %xmm0                 /* p_{j+1}   */
	vsubsd	-24(%rax), %xmm0, %xmm0         /* - p_{j-1} */
	vandpd	k_absmask(%rip), %xmm0, %xmm0   /* dp        */
	vmovsd	144(%rax), %xmm1                /* p_{j+2}   */
	vsubsd	-80(%rax), %xmm1, %xmm1         /* - p_{j-2} */
	vandpd	k_absmask(%rip), %xmm1, %xmm1
	vmaxsd	s_eta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2             /* b = dp/den */
	vmovsd	40(%rax), %xmm3                 /* gamma_j */
	vmulsd	32(%rax), %xmm3, %xmm3          /* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm0             /* Z */
	vmovsd	s_085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	s_010(%rip), %xmm4, %xmm4
	vminsd	s_one(%rip), %xmm4, %xmm4
	vmaxsd	s_zero(%rip), %xmm4, %xmm4      /* a */
	vmovsd	64(%rax), %xmm5                 /* u_{j+1} */
	vcomisd	-48(%rax), %xmm5                /* vs u_{j-1} */
	jae	11f
	vmovsd	s_075(%rip), %xmm6
	vsubsd	%xmm0, %xmm6, %xmm6
	vdivsd	s_050(%rip), %xmm6, %xmm6
	vminsd	s_one(%rip), %xmm6, %xmm6
	vmaxsd	%xmm4, %xmm6, %xmm0
	jmp	12f
11:	vmovsd	s_one(%rip), %xmm0
12:
	.endm

/* ------------------------------------------------------------------ */
/*  WENO reconstruction, 4 variables at a time                        */
/*  %r9 = &q[cell C][0], %ymm14 = broadcast flattening coefficient    */
/* ------------------------------------------------------------------ */
	.macro RECON voff
	vmovupd	\voff-112(%r9), %ymm0      /* q_{-2} = a */
	vmovupd	\voff-56(%r9), %ymm1       /* q_{-1} = b */
	vmovupd	\voff(%r9), %ymm2          /* q_{0}  = c */
	vmovupd	\voff+56(%r9), %ymm3       /* q_{+1} = d */
	vmovupd	\voff+112(%r9), %ymm4      /* q_{+2} = e */

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	vmulpd	k_two(%rip), %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	k_13_12(%rip), %ymm5, %ymm7
	vmulpd	k_four(%rip), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm0, %ymm6
	vmulpd	k_three(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	k_quarter(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	vmulpd	k_two(%rip), %ymm2, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	k_13_12(%rip), %ymm5, %ymm8
	vsubpd	%ymm3, %ymm1, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	k_quarter(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm8, %ymm8
	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	vmulpd	k_two(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	k_13_12(%rip), %ymm5, %ymm9
	vmulpd	k_three(%rip), %ymm2, %ymm6
	vmulpd	k_four(%rip), %ymm3, %ymm15
	vsubpd	%ymm15, %ymm6, %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	k_quarter(%rip), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm9, %ymm9
	/* tau5 = |beta1 - beta3| */
	vsubpd	%ymm9, %ymm7, %ymm5
	vandpd	k_absmask(%rip), %ymm5, %ymm5
	/* t_k = 1 + tau5/(beta_k + 1e-36) */
	vaddpd	k_e36(%rip), %ymm7, %ymm6
	vdivpd	%ymm6, %ymm5, %ymm7
	vaddpd	k_one(%rip), %ymm7, %ymm7
	vaddpd	k_e36(%rip), %ymm8, %ymm6
	vdivpd	%ymm6, %ymm5, %ymm8
	vaddpd	k_one(%rip), %ymm8, %ymm8
	vaddpd	k_e36(%rip), %ymm9, %ymm6
	vdivpd	%ymm6, %ymm5, %ymm9
	vaddpd	k_one(%rip), %ymm9, %ymm9

	/* ---- k = 1 ---- */
	/* P1 = (1/3)a - (7/6)b + (11/6)c */
	vmulpd	k_third(%rip), %ymm0, %ymm6
	vmulpd	k_7_6(%rip), %ymm1, %ymm15
	vsubpd	%ymm15, %ymm6, %ymm6
	vmulpd	k_11_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	k_0_1(%rip), %ymm7, %ymm5
	vmovapd	%ymm5, %ymm11
	vmulpd	%ymm6, %ymm5, %ymm10
	/* M1 = -(1/6)a + (5/6)b + (1/3)c */
	vmulpd	k_1_6(%rip), %ymm0, %ymm6
	vmulpd	k_5_6(%rip), %ymm1, %ymm15
	vsubpd	%ymm6, %ymm15, %ymm6
	vmulpd	k_third(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	k_0_3(%rip), %ymm7, %ymm5
	vmovapd	%ymm5, %ymm13
	vmulpd	%ymm6, %ymm5, %ymm12

	/* ---- k = 2 ---- */
	vmulpd	k_0_6(%rip), %ymm8, %ymm5
	vaddpd	%ymm5, %ymm11, %ymm11
	vaddpd	%ymm5, %ymm13, %ymm13
	/* P2 = -(1/6)b + (5/6)c + (1/3)d */
	vmulpd	k_1_6(%rip), %ymm1, %ymm6
	vmulpd	k_5_6(%rip), %ymm2, %ymm15
	vsubpd	%ymm6, %ymm15, %ymm6
	vmulpd	k_third(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm10, %ymm10
	/* M2 = (1/3)b + (5/6)c - (1/6)d */
	vmulpd	k_third(%rip), %ymm1, %ymm6
	vmulpd	k_5_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	k_1_6(%rip), %ymm3, %ymm15
	vsubpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm12, %ymm12

	/* ---- k = 3 ---- */
	vmulpd	k_0_3(%rip), %ymm9, %ymm5
	vaddpd	%ymm5, %ymm11, %ymm11
	/* P3 = (1/3)c + (5/6)d - (1/6)e */
	vmulpd	k_third(%rip), %ymm2, %ymm6
	vmulpd	k_5_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	k_1_6(%rip), %ymm4, %ymm15
	vsubpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm10, %ymm10
	vmulpd	k_0_1(%rip), %ymm9, %ymm5
	vaddpd	%ymm5, %ymm13, %ymm13
	/* M3 = (11/6)c - (7/6)d + (1/3)e */
	vmulpd	k_11_6(%rip), %ymm2, %ymm6
	vmulpd	k_7_6(%rip), %ymm3, %ymm15
	vsubpd	%ymm15, %ymm6, %ymm6
	vmulpd	k_third(%rip), %ymm4, %ymm15
	vaddpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm12, %ymm12

	/* normalise */
	vdivpd	%ymm11, %ymm10, %ymm10
	vdivpd	%ymm13, %ymm12, %ymm12
	/* flattening blend : f*q_w + (1-f)*c */
	vmulpd	%ymm14, %ymm10, %ymm10
	vmulpd	%ymm14, %ymm12, %ymm12
	vmovupd	k_one(%rip), %ymm5
	vsubpd	%ymm14, %ymm5, %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm10, %ymm10
	vaddpd	%ymm5, %ymm12, %ymm12
	/* monotonicity : (q+ - c)(c - q-) <= 0  ->  both = c */
	vsubpd	%ymm2, %ymm10, %ymm6
	vsubpd	%ymm12, %ymm2, %ymm15
	vmulpd	%ymm15, %ymm6, %ymm6
	vxorpd	%ymm5, %ymm5, %ymm5
	vcmppd	$2, %ymm5, %ymm6, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm10, %ymm10
	vblendvpd %ymm6, %ymm2, %ymm12, %ymm12
	vmovupd	%ymm10, oCURP+\voff(%rbp)
	vmovupd	%ymm12, oCURM+\voff(%rbp)
	.endm

/* ------------------------------------------------------------------ */
/*  zero-flux trigger test:  0 < x < tiny                             */
/* ------------------------------------------------------------------ */
	.macro CHKT off
	vmovsd	\off(%rbp), %xmm4
	vxorpd	%xmm15, %xmm15, %xmm15
	vcomisd	%xmm15, %xmm4
	jbe	13f
	vcomisd	oTINY(%rbp), %xmm4
	jb	.Lzero
13:
	.endm

/* ------------------------------------------------------------------ */
/*  conserved state / physical flux of one side                       */
/* ------------------------------------------------------------------ */
	.macro STATE sb, fa, ua, eo, co
	vmovsd	\sb+0(%rbp), %xmm0         /* rho */
	vmovsd	\sb+8(%rbp), %xmm1         /* u   */
	vmovsd	\sb+16(%rbp), %xmm2        /* v   */
	vmovsd	\sb+24(%rbp), %xmm3        /* w   */
	vmovsd	\sb+32(%rbp), %xmm4        /* p   */
	vmovsd	\sb+40(%rbp), %xmm5        /* gam */
	vmovsd	\sb+48(%rbp), %xmm6        /* eps */
	vmulsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm0, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7
	vmovsd	%xmm7, \co(%rbp)           /* c */
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vmulsd	s_half(%rip), %xmm8, %xmm8
	vaddsd	%xmm6, %xmm8, %xmm8        /* E */
	vmovsd	%xmm8, \eo(%rbp)
	vmovsd	%xmm0, \ua+0(%rbp)
	vmulsd	%xmm0, %xmm1, %xmm9        /* rho*u */
	vmovsd	%xmm9, \ua+8(%rbp)
	vmulsd	%xmm0, %xmm2, %xmm10
	vmovsd	%xmm10, \ua+16(%rbp)
	vmulsd	%xmm0, %xmm3, %xmm11
	vmovsd	%xmm11, \ua+24(%rbp)
	vmovsd	%xmm8, \ua+32(%rbp)
	vmovsd	%xmm9, \fa+0(%rbp)
	vmulsd	%xmm1, %xmm9, %xmm12
	vaddsd	%xmm4, %xmm12, %xmm12
	vmovsd	%xmm12, \fa+8(%rbp)
	vmulsd	%xmm2, %xmm9, %xmm12
	vmovsd	%xmm12, \fa+16(%rbp)
	vmulsd	%xmm3, %xmm9, %xmm12
	vmovsd	%xmm12, \fa+24(%rbp)
	vaddsd	%xmm4, %xmm8, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	vmovsd	%xmm12, \fa+32(%rbp)
	.endm

/* ------------------------------------------------------------------ */
/*  HLLC intermediate state                                           */
/* ------------------------------------------------------------------ */
	.macro USTAR sb, ua, no, dno, eo, usa
	vmovsd	\no(%rbp), %xmm0
	vdivsd	\dno(%rbp), %xmm0, %xmm0       /* k = N/D */
	vmovsd	\ua+0(%rbp), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1            /* rho*N/D */
	vmovsd	%xmm1, \usa+0(%rbp)
	vmulsd	oQSTAR(%rbp), %xmm1, %xmm2
	vmovsd	%xmm2, \usa+8(%rbp)
	vmovsd	\ua+16(%rbp), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, \usa+16(%rbp)
	vmovsd	\ua+24(%rbp), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, \usa+24(%rbp)
	vmovsd	\eo(%rbp), %xmm3
	vmulsd	\no(%rbp), %xmm3, %xmm3        /* E*N */
	vmovsd	oPSTAR(%rbp), %xmm4
	vmulsd	oQSTAR(%rbp), %xmm4, %xmm4     /* p* q* */
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	\sb+32(%rbp), %xmm4
	vmulsd	\sb+8(%rbp), %xmm4, %xmm4      /* p u */
	vsubsd	%xmm4, %xmm3, %xmm3
	vdivsd	\dno(%rbp), %xmm3, %xmm3
	vmovsd	%xmm3, \usa+32(%rbp)
	.endm

/* ================================================================== */
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$1152, %rsp

	mov	%rdi, %r12                 /* n            */
	mov	%rdx, %r13                 /* shock        */
	mov	%r8, %r14                  /* flux (face0) */
	vmovsd	%xmm0, oTINY(%rbp)
	vmovsd	%xmm1, oSMALLD(%rbp)
	vmovsd	%xmm2, oSMALLP(%rbp)
	vmovsd	%xmm3, oCVISC(%rbp)
	mov	%rcx, oHYBRID(%rbp)

	lea	224(%rsi), %r15            /* &cell 0 */

	/* initial flattening values f~_{-2}, f~_{-1}, f~_{0} */
	lea	-112(%r15), %rax
	FTILDE
	vmovsd	%xmm0, oFT0(%rbp)
	lea	-56(%r15), %rax
	FTILDE
	vmovsd	%xmm0, oFT1(%rbp)
	mov	%r15, %rax
	FTILDE
	vmovsd	%xmm0, oFT2(%rbp)

	lea	-56(%r15), %r9             /* &cell C, C = -1 */
	movq	$-1, %rbx

/* ------------------------------------------------------------------ */
.Lloop:
	cmpq	$0, %rbx
	jl	.Lnoshift
	vmovsd	oFT1(%rbp), %xmm0
	vmovsd	%xmm0, oFT0(%rbp)
	vmovsd	oFT2(%rbp), %xmm0
	vmovsd	%xmm0, oFT1(%rbp)
	lea	56(%r9), %rax              /* cell C+1 */
	FTILDE
	vmovsd	%xmm0, oFT2(%rbp)
.Lnoshift:
	/* f_C = min of the three */
	vmovsd	oFT0(%rbp), %xmm0
	vminsd	oFT1(%rbp), %xmm0, %xmm0
	vminsd	oFT2(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, oFLAT(%rbp)
	vbroadcastsd oFLAT(%rbp), %ymm14

	RECON 0
	RECON 24

	cmpq	$0, %rbx
	jl	.Lrotate

/* ---------------- face flux, face f = C ------------------------- */
	/* clamp densities / pressures */
	vmovsd	oSMALLD(%rbp), %xmm0
	vmaxsd	oPREVP+0(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, oPREVP+0(%rbp)
	vmaxsd	oCURM+0(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, oCURM+0(%rbp)
	vmovsd	oSMALLP(%rbp), %xmm0
	vmaxsd	oPREVP+32(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, oPREVP+32(%rbp)
	vmaxsd	oCURM+32(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, oCURM+32(%rbp)

	CHKT oPREVP+0
	CHKT oPREVP+32
	CHKT oCURM+0
	CHKT oCURM+32

	STATE oPREVP, oFL, oUL, oEL, oCLV
	STATE oCURM,  oFR, oUR, oER, oCRV

	/* wave speeds */
	vmovsd	oPREVP+8(%rbp), %xmm1      /* uL */
	vmovsd	oCURM+8(%rbp), %xmm2       /* uR */
	vmovsd	oCLV(%rbp), %xmm3
	vmovsd	oCRV(%rbp), %xmm4
	vsubsd	%xmm3, %xmm1, %xmm5
	vsubsd	%xmm4, %xmm2, %xmm6
	vminsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, oSL(%rbp)
	vaddsd	%xmm3, %xmm1, %xmm5
	vaddsd	%xmm4, %xmm2, %xmm6
	vmaxsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, oSR(%rbp)

	/* N_s = S_s - u_s */
	vmovsd	oSL(%rbp), %xmm5
	vsubsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, oNL(%rbp)
	vmovsd	oSR(%rbp), %xmm6
	vsubsd	%xmm2, %xmm6, %xmm6
	vmovsd	%xmm6, oNR(%rbp)

	/* q* */
	vmovsd	oCURM+0(%rbp), %xmm0           /* rhoR */
	vmulsd	oCURM+8(%rbp), %xmm0, %xmm1
	vmulsd	oNR(%rbp), %xmm1, %xmm1        /* rhoR uR NR */
	vmovsd	oPREVP+0(%rbp), %xmm2          /* rhoL */
	vmulsd	oPREVP+8(%rbp), %xmm2, %xmm3
	vmulsd	oNL(%rbp), %xmm3, %xmm3        /* rhoL uL NL */
	vsubsd	%xmm3, %xmm1, %xmm1
	vaddsd	oPREVP+32(%rbp), %xmm1, %xmm1
	vsubsd	oCURM+32(%rbp), %xmm1, %xmm1
	vmulsd	oNR(%rbp), %xmm0, %xmm4        /* rhoR NR */
	vmulsd	oNL(%rbp), %xmm2, %xmm5        /* rhoL NL */
	vsubsd	%xmm5, %xmm4, %xmm4
	vdivsd	%xmm4, %xmm1, %xmm1
	vmovsd	%xmm1, oQSTAR(%rbp)

	/* p* = rhoL NL (q* - uL) + pL */
	vsubsd	oPREVP+8(%rbp), %xmm1, %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	oPREVP+32(%rbp), %xmm6, %xmm6
	vmovsd	%xmm6, oPSTAR(%rbp)

	/* D_s = S_s - q* */
	vmovsd	oSL(%rbp), %xmm7
	vsubsd	%xmm1, %xmm7, %xmm7
	vmovsd	%xmm7, oDL(%rbp)
	vmovsd	oSR(%rbp), %xmm7
	vsubsd	%xmm1, %xmm7, %xmm7
	vmovsd	%xmm7, oDR(%rbp)

	USTAR oPREVP, oUL, oNL, oDL, oEL, oUSL
	USTAR oCURM,  oUR, oNR, oDR, oER, oUSR

	/* ---- choose the flux ---- */
	movq	oHYBRID(%rbp), %rax
	testq	%rax, %rax
	je	.Lhllc
	cmpq	$0, (%r13,%rbx,8)              /* shock of cell C-1 */
	jne	.Lhll
	cmpq	$0, 8(%r13,%rbx,8)             /* shock of cell C   */
	jne	.Lhll

.Lhllc:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	oSL(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jae	.LcopyFL                       /* S_L >= 0 */
	vmovsd	oQSTAR(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jae	.LcaseL                        /* q* >= 0  */
	vmovsd	oSR(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jae	.LcaseR                        /* S_R >= 0 */
	jmp	.LcopyFR

.LcaseL:                                       /* F_L + S_L (U*_L - U_L) */
	vbroadcastsd oSL(%rbp), %ymm0
	vmovupd	oUSL(%rbp), %ymm1
	vsubpd	oUL(%rbp), %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	oFL(%rbp), %ymm1, %ymm1
	vmovupd	%ymm1, oOUT(%rbp)
	vmovsd	oUSL+32(%rbp), %xmm1
	vsubsd	oUL+32(%rbp), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	oFL+32(%rbp), %xmm1, %xmm1
	vmovsd	%xmm1, oOUT+32(%rbp)
	jmp	.Lvisc

.LcaseR:                                       /* F_R + S_R (U*_R - U_R) */
	vbroadcastsd oSR(%rbp), %ymm0
	vmovupd	oUSR(%rbp), %ymm1
	vsubpd	oUR(%rbp), %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	oFR(%rbp), %ymm1, %ymm1
	vmovupd	%ymm1, oOUT(%rbp)
	vmovsd	oUSR+32(%rbp), %xmm1
	vsubsd	oUR+32(%rbp), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	oFR+32(%rbp), %xmm1, %xmm1
	vmovsd	%xmm1, oOUT+32(%rbp)
	jmp	.Lvisc

.Lhll:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	oSL(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	ja	.LcopyFL                       /* S_L > 0 */
	vmovsd	oSR(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jb	.LcopyFR                       /* S_R < 0 */
	/* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
	vbroadcastsd oSR(%rbp), %ymm2
	vbroadcastsd oSL(%rbp), %ymm3
	vmovupd	oFL(%rbp), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	oFR(%rbp), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	oUR(%rbp), %ymm1
	vsubpd	oUL(%rbp), %ymm1, %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vsubpd	%ymm3, %ymm2, %ymm4
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, oOUT(%rbp)
	vmovsd	oFL+32(%rbp), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	oFR+32(%rbp), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	oUR+32(%rbp), %xmm1
	vsubsd	oUL+32(%rbp), %xmm1, %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vsubsd	%xmm3, %xmm2, %xmm4
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, oOUT+32(%rbp)
	jmp	.Lvisc

.LcopyFL:
	vmovupd	oFL(%rbp), %ymm0
	vmovupd	%ymm0, oOUT(%rbp)
	vmovsd	oFL+32(%rbp), %xmm0
	vmovsd	%xmm0, oOUT+32(%rbp)
	jmp	.Lvisc

.LcopyFR:
	vmovupd	oFR(%rbp), %ymm0
	vmovupd	%ymm0, oOUT(%rbp)
	vmovsd	oFR+32(%rbp), %xmm0
	vmovsd	%xmm0, oOUT+32(%rbp)
	jmp	.Lvisc

.Lzero:
	vxorpd	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, oOUT(%rbp)
	vmovsd	%xmm0, oOUT+32(%rbp)

/* ---------------- artificial viscosity + store ------------------- */
.Lvisc:
	vmovsd	-48(%r9), %xmm0                /* u_A */
	vsubsd	8(%r9), %xmm0, %xmm0           /* u_A - u_B */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	oCVISC(%rbp), %xmm0, %xmm0     /* nu */

	vmovsd	-56(%r9), %xmm2                /* rho_A */
	vmovsd	(%r9), %xmm3                   /* rho_B */

	vsubsd	%xmm3, %xmm2, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	oOUT+0(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 0(%r14)

	vmulsd	-48(%r9), %xmm2, %xmm4
	vmulsd	8(%r9), %xmm3, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	oOUT+8(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 8(%r14)

	vmulsd	-40(%r9), %xmm2, %xmm4
	vmulsd	16(%r9), %xmm3, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	oOUT+16(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%r14)

	vmulsd	-32(%r9), %xmm2, %xmm4
	vmulsd	24(%r9), %xmm3, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	oOUT+24(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 24(%r14)

	/* E^v_A */
	vmovsd	-48(%r9), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm6
	vmovsd	-40(%r9), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	-32(%r9), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vmulsd	s_half(%rip), %xmm6, %xmm6
	vaddsd	-8(%r9), %xmm6, %xmm6
	/* E^v_B */
	vmovsd	8(%r9), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm7
	vmovsd	16(%r9), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmovsd	24(%r9), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vmulsd	s_half(%rip), %xmm7, %xmm7
	vaddsd	48(%r9), %xmm7, %xmm7

	vsubsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vaddsd	oOUT+32(%rbp), %xmm6, %xmm6
	vmovsd	%xmm6, 32(%r14)

	addq	$40, %r14

/* ---------------- rotate and advance ---------------------------- */
.Lrotate:
	vmovupd	oCURP+0(%rbp), %ymm0
	vmovupd	%ymm0, oPREVP+0(%rbp)
	vmovupd	oCURP+24(%rbp), %ymm0
	vmovupd	%ymm0, oPREVP+24(%rbp)

	addq	$56, %r9
	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lloop

	vzeroupper
	add	$1152, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
	.section .rodata
	.align	32
k_absmask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
k_one:
	.double	1.0, 1.0, 1.0, 1.0
k_two:
	.double	2.0, 2.0, 2.0, 2.0
k_three:
	.double	3.0, 3.0, 3.0, 3.0
k_four:
	.double	4.0, 4.0, 4.0, 4.0
k_quarter:
	.double	0.25, 0.25, 0.25, 0.25
k_13_12:
	.double	1.0833333333333333333333, 1.0833333333333333333333
	.double	1.0833333333333333333333, 1.0833333333333333333333
k_third:
	.double	0.3333333333333333333333, 0.3333333333333333333333
	.double	0.3333333333333333333333, 0.3333333333333333333333
k_1_6:
	.double	0.1666666666666666666667, 0.1666666666666666666667
	.double	0.1666666666666666666667, 0.1666666666666666666667
k_5_6:
	.double	0.8333333333333333333333, 0.8333333333333333333333
	.double	0.8333333333333333333333, 0.8333333333333333333333
k_7_6:
	.double	1.1666666666666666666667, 1.1666666666666666666667
	.double	1.1666666666666666666667, 1.1666666666666666666667
k_11_6:
	.double	1.8333333333333333333333, 1.8333333333333333333333
	.double	1.8333333333333333333333, 1.8333333333333333333333
k_e36:
	.double	1e-36, 1e-36, 1e-36, 1e-36
k_0_1:
	.double	0.1, 0.1, 0.1, 0.1
k_0_6:
	.double	0.6, 0.6, 0.6, 0.6
k_0_3:
	.double	0.3, 0.3, 0.3, 0.3

	.align	8
s_zero:	.double	0.0
s_one:	.double	1.0
s_half:	.double	0.5
s_085:	.double	0.85
s_075:	.double	0.75
s_010:	.double	0.1
s_050:	.double	0.5
s_eta:	.double	1e-99

	.section	.note.GNU-stack,"",@progbits
