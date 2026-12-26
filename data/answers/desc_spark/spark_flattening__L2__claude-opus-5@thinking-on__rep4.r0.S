/* spark_flattening: flattening coefficients, x86-64 SysV, AVX2 (no AVX-512) */

	.text

/* ------------------------------------------------------------------ */
/* scalar f_j ; %r8 = &q[7*(j+3)] (cell j) ; clobbers xmm0-xmm5       */
/* ------------------------------------------------------------------ */
	.macro SF out
	vmovsd	88(%r8), %xmm0			/* p[j+1]            */
	vsubsd	-24(%r8), %xmm0, %xmm0		/* - p[j-1]          */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* dp                */
	vmovsd	144(%r8), %xmm1			/* p[j+2]            */
	vsubsd	-80(%r8), %xmm1, %xmm1		/* - p[j-2]          */
	vandpd	.LCabs(%rip), %xmm1, %xmm1
	vmaxsd	.LCeta(%rip), %xmm1, %xmm1	/* max(eta,|..|)     */
	vdivsd	%xmm1, %xmm0, %xmm2		/* b                 */
	vmovsd	.LC085(%rip), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3		/* 0.85 - b          */
	vdivsd	.LCd1(%rip), %xmm3, %xmm3	/* /(0.85-0.75)      */
	vminsd	.LC1(%rip), %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vmaxsd	%xmm4, %xmm3, %xmm3		/* a                 */
	vmovsd	32(%r8), %xmm4			/* p[j]              */
	vmulsd	40(%r8), %xmm4, %xmm4		/* gamma*p           */
	vdivsd	%xmm4, %xmm0, %xmm4		/* Z                 */
	vmovsd	.LC075(%rip), %xmm5
	vsubsd	%xmm4, %xmm5, %xmm5		/* 0.75 - Z          */
	vaddsd	%xmm5, %xmm5, %xmm5		/* /(0.75-0.25)      */
	vminsd	.LC1(%rip), %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm3, %xmm5		/* f = max(a,.)      */
	vmovsd	64(%r8), %xmm1			/* u[j+1]            */
	vcmpnltsd -48(%r8), %xmm1, %xmm1	/* !(u[j+1]<u[j-1])  */
	vblendvpd %xmm1, .LC1(%rip), %xmm5, \out
	.endm

/* ------------------------------------------------------------------ */
/* scalar driver: %rax = first output index, %r10 = count (>0)        */
/* ------------------------------------------------------------------ */
	.macro SCALARLOOP id
	imul	$56, %rax, %r11
	leaq	112(%rsi,%r11), %r8		/* cell (i_lo-1)     */
	SF	%xmm6				/* f(i_lo-1)         */
	addq	$56, %r8
	SF	%xmm7				/* f(i_lo)           */
	leaq	(%rdx,%rax,8), %r11
.Lsl\id:
	addq	$56, %r8
	SF	%xmm8				/* f(i+1)            */
	vminsd	%xmm7, %xmm6, %xmm0
	vminsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	vmovapd	%xmm7, %xmm6
	vmovapd	%xmm8, %xmm7
	addq	$8, %r11
	decq	%r10
	jnz	.Lsl\id
	.endm

/* ------------------------------------------------------------------ */
/* build ymm = [m(o0),m(o1),m(o2),m(o3)] , base %r8 , scratch ymm0    */
/* ------------------------------------------------------------------ */
	.macro B4 out, o0, o1, o2, o3
	vbroadcastsd \o0(%r8), \out
	vbroadcastsd \o1(%r8), %ymm0
	vblendpd $0x2, %ymm0, \out, \out
	vbroadcastsd \o2(%r8), %ymm0
	vblendpd $0x4, %ymm0, \out, \out
	vbroadcastsd \o3(%r8), %ymm0
	vblendpd $0x8, %ymm0, \out, \out
	.endm

/* ------------------------------------------------------------------ */
/* vector f_j..f_j+3 ; %r8 = cell j ; ymm9=1.0 ymm10=|.| ymm11=0.85   */
/* ymm12=0.75 ; clobbers ymm0-ymm8 ; result in \out (ymm13/ymm14)     */
/* ------------------------------------------------------------------ */
	.macro VF out
	B4	%ymm1, -80, -24, 32, 88		/* p[j-2..j+1]       */
	B4	%ymm2, 144, 200, 256, 312	/* p[j+2..j+5]       */
	vperm2f128 $0x21, %ymm2, %ymm1, %ymm3	/* p[j..j+3]         */
	vpalignr $8, %ymm1, %ymm3, %ymm4	/* p[j-1..j+2]       */
	vpalignr $8, %ymm3, %ymm2, %ymm5	/* p[j+1..j+4]       */
	B4	%ymm6, -48, 8, 64, 120		/* u[j-1..j+2]       */
	B4	%ymm7, 64, 120, 176, 232	/* u[j+1..j+4]       */
	B4	%ymm8, 40, 96, 152, 208		/* gamma[j..j+3]     */
	vsubpd	%ymm4, %ymm5, %ymm4		/* p[j+1]-p[j-1]     */
	vandpd	%ymm10, %ymm4, %ymm4		/* dp                */
	vsubpd	%ymm1, %ymm2, %ymm5		/* p[j+2]-p[j-2]     */
	vandpd	%ymm10, %ymm5, %ymm5
	vmaxpd	.LCeta(%rip), %ymm5, %ymm5	/* max(eta,|..|)     */
	vdivpd	%ymm5, %ymm4, %ymm1		/* b                 */
	vsubpd	%ymm1, %ymm11, %ymm2		/* 0.85 - b          */
	vdivpd	.LCd1(%rip), %ymm2, %ymm2	/* /(0.85-0.75)      */
	vminpd	%ymm9, %ymm2, %ymm2
	vmaxpd	.LCzero(%rip), %ymm2, %ymm2	/* a                 */
	vmulpd	%ymm3, %ymm8, %ymm3		/* gamma*p           */
	vdivpd	%ymm3, %ymm4, %ymm3		/* Z                 */
	vsubpd	%ymm3, %ymm12, %ymm5		/* 0.75 - Z          */
	vaddpd	%ymm5, %ymm5, %ymm5		/* /(0.75-0.25)      */
	vminpd	%ymm9, %ymm5, %ymm5
	vmaxpd	%ymm5, %ymm2, %ymm5		/* f = max(a,.)      */
	vcmpnltpd %ymm6, %ymm7, %ymm0		/* !(u[j+1]<u[j-1])  */
	vblendvpd %ymm0, %ymm9, %ymm5, \out
	.endm

/* ------------------------------------------------------------------ */
	.p2align 4
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	testq	%rdi, %rdi
	jle	.Lexit
	cmpq	$16, %rdi
	jb	.Lsmall

	/* outputs 0 and 1 scalar */
	xorl	%eax, %eax
	movq	$2, %r10
	SCALARLOOP 1

	/* K = (n-6)/4 + 1 vector blocks, j = 3,7,...  (j <= n-3) */
	leaq	-6(%rdi), %rcx
	shrq	$2, %rcx
	incq	%rcx
	leaq	2(,%rcx,4), %r9			/* first tail output */

	vmovapd	.LC1(%rip), %ymm9
	vmovapd	.LCabs(%rip), %ymm10
	vmovapd	.LC085(%rip), %ymm11
	vmovapd	.LC075(%rip), %ymm12

	leaq	112(%rsi), %r8			/* cell j = -1       */
	VF	%ymm13				/* f[-1..2]          */
	addq	$224, %r8			/* cell j = 3        */
	leaq	16(%rdx), %r11			/* &flat[2]          */
	.p2align 4
.Lvloop:
	VF	%ymm14				/* f[j..j+3]         */
	vperm2f128 $0x21, %ymm14, %ymm13, %ymm15 /* f[j-2..j+1]      */
	vpalignr $8, %ymm15, %ymm14, %ymm0	/* f[j-1..j+2]       */
	vminpd	%ymm15, %ymm0, %ymm0
	vminpd	%ymm14, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)			/* flat[j-1..j+2]    */
	vmovapd	%ymm14, %ymm13
	addq	$224, %r8
	addq	$32, %r11
	decq	%rcx
	jnz	.Lvloop
	vzeroupper

	movq	%rdi, %r10
	subq	%r9, %r10			/* tail count (0..3) */
	jz	.Lexit
	movq	%r9, %rax
	SCALARLOOP 2
.Lexit:
	ret

.Lsmall:
	xorl	%eax, %eax
	movq	%rdi, %r10
	SCALARLOOP 3
	ret
	.size	spark_flattening, .-spark_flattening

/* ------------------------------------------------------------------ */
	.section .rodata
	.p2align 5
.LCabs:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LC1:
	.quad	0x3ff0000000000000, 0x3ff0000000000000
	.quad	0x3ff0000000000000, 0x3ff0000000000000
.LC085:
	.quad	0x3feb333333333333, 0x3feb333333333333
	.quad	0x3feb333333333333, 0x3feb333333333333
.LC075:
	.quad	0x3fe8000000000000, 0x3fe8000000000000
	.quad	0x3fe8000000000000, 0x3fe8000000000000
.LCzero:
	.quad	0, 0, 0, 0
/* exact double value of (0.85 - 0.75) */
.LCd1:
	.quad	0x3fb9999999999998, 0x3fb9999999999998
	.quad	0x3fb9999999999998, 0x3fb9999999999998
.LCeta:
	.double	1e-99, 1e-99, 1e-99, 1e-99

	.section .note.GNU-stack,"",@progbits
