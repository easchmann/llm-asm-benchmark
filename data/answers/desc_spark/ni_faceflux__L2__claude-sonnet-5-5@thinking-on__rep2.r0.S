	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

	.equ	VL, 0
	.equ	VR, 56
	.equ	TINY, 112
	.equ	SMALLD, 120
	.equ	SMALLP, 128
	.equ	CVISC, 136
	.equ	EL, 144
	.equ	ER, 152
	.equ	SLs, 160
	.equ	SRs, 168
	.equ	QS, 176
	.equ	PS, 184
	.equ	FL, 192
	.equ	FRr, 232
	.equ	UL, 272
	.equ	UR, 312
	.equ	FRES, 352

/* STATE V,E,F,U : energy, flux and conserved vector of a face state */
	.macro STATE V, E, F, U
	vmovsd	\V+0(%rsp), %xmm0
	vmovsd	\V+8(%rsp), %xmm1
	vmovsd	\V+16(%rsp), %xmm2
	vmovsd	\V+24(%rsp), %xmm3
	vmovsd	\V+32(%rsp), %xmm4
	vmovsd	\V+48(%rsp), %xmm5
	vmulsd	%xmm1, %xmm1, %xmm6
	vmulsd	%xmm2, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm3, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	Lhalf(%rip), %xmm0, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vmovsd	%xmm7, \E(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm8
	vmulsd	%xmm1, %xmm8, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmulsd	%xmm2, %xmm8, %xmm10
	vmulsd	%xmm3, %xmm8, %xmm11
	vaddsd	%xmm4, %xmm7, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	vmovsd	%xmm8, \F+0(%rsp)
	vmovsd	%xmm9, \F+8(%rsp)
	vmovsd	%xmm10, \F+16(%rsp)
	vmovsd	%xmm11, \F+24(%rsp)
	vmovsd	%xmm12, \F+32(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm13
	vmulsd	%xmm3, %xmm0, %xmm14
	vmovsd	%xmm0, \U+0(%rsp)
	vmovsd	%xmm8, \U+8(%rsp)
	vmovsd	%xmm13, \U+16(%rsp)
	vmovsd	%xmm14, \U+24(%rsp)
	vmovsd	%xmm7, \U+32(%rsp)
	.endm

	.macro CS V, r
	vmovsd	\V+40(%rsp), \r
	vmulsd	\V+32(%rsp), \r, \r
	vdivsd	\V+0(%rsp), \r, \r
	vsqrtsd	\r, \r, \r
	.endm

	.macro COPYF F
	vmovups	\F+0(%rsp), %xmm0
	vmovups	%xmm0, FRES+0(%rsp)
	vmovups	\F+16(%rsp), %xmm0
	vmovups	%xmm0, FRES+16(%rsp)
	vmovsd	\F+32(%rsp), %xmm0
	vmovsd	%xmm0, FRES+32(%rsp)
	.endm

	.macro FSTAR V, E, F, U, S
	vmovsd	\S(%rsp), %xmm8
	vmovsd	\V+8(%rsp), %xmm9
	vsubsd	%xmm9, %xmm8, %xmm9
	vmovsd	QS(%rsp), %xmm12
	vsubsd	%xmm12, %xmm8, %xmm10
	vmovsd	\V+0(%rsp), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm1
	vdivsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm12, %xmm1, %xmm2
	vmulsd	\V+16(%rsp), %xmm0, %xmm3
	vmulsd	%xmm9, %xmm3, %xmm3
	vdivsd	%xmm10, %xmm3, %xmm3
	vmulsd	\V+24(%rsp), %xmm0, %xmm4
	vmulsd	%xmm9, %xmm4, %xmm4
	vdivsd	%xmm10, %xmm4, %xmm4
	vmovsd	\E(%rsp), %xmm5
	vmulsd	%xmm9, %xmm5, %xmm5
	vmovsd	PS(%rsp), %xmm6
	vmulsd	%xmm12, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	\V+32(%rsp), %xmm6
	vmulsd	\V+8(%rsp), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm10, %xmm5, %xmm5
	vsubsd	\U+0(%rsp), %xmm1, %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	\F+0(%rsp), %xmm1, %xmm1
	vmovsd	%xmm1, FRES+0(%rsp)
	vsubsd	\U+8(%rsp), %xmm2, %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vaddsd	\F+8(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, FRES+8(%rsp)
	vsubsd	\U+16(%rsp), %xmm3, %xmm3
	vmulsd	%xmm8, %xmm3, %xmm3
	vaddsd	\F+16(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, FRES+16(%rsp)
	vsubsd	\U+24(%rsp), %xmm4, %xmm4
	vmulsd	%xmm8, %xmm4, %xmm4
	vaddsd	\F+24(%rsp), %xmm4, %xmm4
	vmovsd	%xmm4, FRES+24(%rsp)
	vsubsd	\U+32(%rsp), %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	\F+32(%rsp), %xmm5, %xmm5
	vmovsd	%xmm5, FRES+32(%rsp)
	.endm

	.macro HLLC i
	vmulsd	FL+\i(%rsp), %xmm1, %xmm4
	vmulsd	FRr+\i(%rsp), %xmm0, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmovsd	UR+\i(%rsp), %xmm5
	vsubsd	UL+\i(%rsp), %xmm5, %xmm5
	vmulsd	%xmm5, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, FRES+\i(%rsp)
	.endm

	.macro WCELL off
	vmovsd	\off+0(%rax), %xmm0
	vmovsd	\off+8(%rax), %xmm5
	vmovsd	\off+16(%rax), %xmm6
	vmovsd	\off+24(%rax), %xmm7
	vmulsd	%xmm5, %xmm5, %xmm8
	vmulsd	%xmm6, %xmm6, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm7, %xmm7, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	Lhalf(%rip), %xmm0, %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	\off+48(%rax), %xmm9, %xmm4
	vmulsd	%xmm0, %xmm5, %xmm1
	vmulsd	%xmm0, %xmm6, %xmm2
	vmulsd	%xmm0, %xmm7, %xmm3
	.endm

ni_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$440, %rsp
	vmovsd	%xmm0, TINY(%rsp)
	vmovsd	%xmm1, SMALLD(%rsp)
	vmovsd	%xmm2, SMALLP(%rsp)
	vmovsd	%xmm3, CVISC(%rsp)
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbx
	xorl	%ebp, %ebp

.Lloop:
	imulq	$56, %rbp, %rax
	leaq	112(%r13,%rax), %rdi
	call	.Lflatten
	movq	%rsp, %rsi
	xorl	%edx, %edx
	call	.Lrecon
	imulq	$56, %rbp, %rax
	leaq	168(%r13,%rax), %rdi
	call	.Lflatten
	leaq	VR(%rsp), %rsi
	movl	$1, %edx
	call	.Lrecon

	/* floors */
	vmovsd	SMALLD(%rsp), %xmm0
	vmovsd	SMALLP(%rsp), %xmm2
	vmaxsd	VL+0(%rsp), %xmm0, %xmm1
	vmovsd	%xmm1, VL+0(%rsp)
	vmaxsd	VR+0(%rsp), %xmm0, %xmm1
	vmovsd	%xmm1, VR+0(%rsp)
	vmaxsd	VL+32(%rsp), %xmm2, %xmm1
	vmovsd	%xmm1, VL+32(%rsp)
	vmaxsd	VR+32(%rsp), %xmm2, %xmm1
	vmovsd	%xmm1, VR+32(%rsp)

	/* hybrid-and-shock flag in r10 */
	xorl	%r10d, %r10d
	testq	%r15, %r15
	jz	.Lnoh
	movq	(%r14,%rbp,8), %rax
	orq	8(%r14,%rbp,8), %rax
	setnz	%r10b
.Lnoh:
	/* tiny check */
	vmovsd	TINY(%rsp), %xmm0
	vucomisd	VL+0(%rsp), %xmm0
	ja	.Lzero
	vucomisd	VR+0(%rsp), %xmm0
	ja	.Lzero
	vucomisd	VL+32(%rsp), %xmm0
	ja	.Lzero
	vucomisd	VR+32(%rsp), %xmm0
	ja	.Lzero

	STATE	VL, EL, FL, UL
	STATE	VR, ER, FRr, UR

	CS	VL, %xmm0
	CS	VR, %xmm1
	vmovsd	VL+8(%rsp), %xmm2
	vmovsd	VR+8(%rsp), %xmm4
	vsubsd	%xmm0, %xmm2, %xmm3
	vsubsd	%xmm1, %xmm4, %xmm5
	vminsd	%xmm5, %xmm3, %xmm3
	vmovsd	%xmm3, SLs(%rsp)
	vaddsd	%xmm0, %xmm2, %xmm3
	vaddsd	%xmm1, %xmm4, %xmm5
	vmaxsd	%xmm5, %xmm3, %xmm3
	vmovsd	%xmm3, SRs(%rsp)

	testq	%r10, %r10
	jnz	.Lhyb

	vxorpd	%xmm7, %xmm7, %xmm7
	vmovsd	SLs(%rsp), %xmm0
	vucomisd	%xmm7, %xmm0
	jae	.LcopyFL

	vmovsd	SLs(%rsp), %xmm0
	vmovsd	SRs(%rsp), %xmm1
	vsubsd	VR+8(%rsp), %xmm1, %xmm2
	vsubsd	VL+8(%rsp), %xmm0, %xmm3
	vmovsd	VR+0(%rsp), %xmm4
	vmulsd	VR+8(%rsp), %xmm4, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	VL+0(%rsp), %xmm6
	vmulsd	VL+8(%rsp), %xmm6, %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	VL+32(%rsp), %xmm5, %xmm5
	vsubsd	VR+32(%rsp), %xmm5, %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm6, %xmm8
	vsubsd	%xmm8, %xmm4, %xmm4
	vdivsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, QS(%rsp)
	vsubsd	VL+8(%rsp), %xmm5, %xmm9
	vmulsd	%xmm9, %xmm8, %xmm9
	vaddsd	VL+32(%rsp), %xmm9, %xmm9
	vmovsd	%xmm9, PS(%rsp)

	vxorpd	%xmm7, %xmm7, %xmm7
	vucomisd	%xmm7, %xmm5
	jae	.LstarL
	vmovsd	SRs(%rsp), %xmm1
	vucomisd	%xmm7, %xmm1
	jae	.LstarR
	jmp	.LcopyFR

.LstarL:
	FSTAR	VL, EL, FL, UL, SLs
	jmp	.Lvisc
.LstarR:
	FSTAR	VR, ER, FRr, UR, SRs
	jmp	.Lvisc
.LcopyFL:
	COPYF	FL
	jmp	.Lvisc
.LcopyFR:
	COPYF	FRr
	jmp	.Lvisc

.Lhyb:
	vxorpd	%xmm7, %xmm7, %xmm7
	vmovsd	SLs(%rsp), %xmm0
	vucomisd	%xmm7, %xmm0
	ja	.LcopyFL
	vmovsd	SRs(%rsp), %xmm1
	vucomisd	%xmm1, %xmm7
	ja	.LcopyFR
	vsubsd	%xmm0, %xmm1, %xmm2
	vmulsd	%xmm0, %xmm1, %xmm3
	HLLC	0
	HLLC	8
	HLLC	16
	HLLC	24
	HLLC	32
	jmp	.Lvisc

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovups	%xmm0, FRES+0(%rsp)
	vmovups	%xmm0, FRES+16(%rsp)
	vmovsd	%xmm0, FRES+32(%rsp)

.Lvisc:
	imulq	$56, %rbp, %rax
	leaq	112(%r13,%rax), %rax
	WCELL	0
	vmovapd	%xmm0, %xmm10
	vmovapd	%xmm1, %xmm11
	vmovapd	%xmm2, %xmm12
	vmovapd	%xmm3, %xmm13
	vmovapd	%xmm4, %xmm14
	WCELL	56
	vsubsd	%xmm0, %xmm10, %xmm10
	vsubsd	%xmm1, %xmm11, %xmm11
	vsubsd	%xmm2, %xmm12, %xmm12
	vsubsd	%xmm3, %xmm13, %xmm13
	vsubsd	%xmm4, %xmm14, %xmm14
	vmovsd	8(%rax), %xmm5
	vsubsd	64(%rax), %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vmaxsd	%xmm6, %xmm5, %xmm5
	vmulsd	CVISC(%rsp), %xmm5, %xmm15
	imulq	$40, %rbp, %rcx
	addq	%rbx, %rcx
	vmulsd	%xmm15, %xmm10, %xmm10
	vaddsd	FRES+0(%rsp), %xmm10, %xmm10
	vmovsd	%xmm10, 0(%rcx)
	vmulsd	%xmm15, %xmm11, %xmm11
	vaddsd	FRES+8(%rsp), %xmm11, %xmm11
	vmovsd	%xmm11, 8(%rcx)
	vmulsd	%xmm15, %xmm12, %xmm12
	vaddsd	FRES+16(%rsp), %xmm12, %xmm12
	vmovsd	%xmm12, 16(%rcx)
	vmulsd	%xmm15, %xmm13, %xmm13
	vaddsd	FRES+24(%rsp), %xmm13, %xmm13
	vmovsd	%xmm13, 24(%rcx)
	vmulsd	%xmm15, %xmm14, %xmm14
	vaddsd	FRES+32(%rsp), %xmm14, %xmm14
	vmovsd	%xmm14, 32(%rcx)

	incq	%rbp
	cmpq	%r12, %rbp
	jle	.Lloop

	vzeroupper
	addq	$440, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* flatten: rdi = pointer to cell C, returns f_C in xmm0 */
.Lflatten:
	vmovsd	88(%rdi), %xmm1
	vsubsd	-24(%rdi), %xmm1, %xmm1
	vandpd	Labsmask(%rip), %xmm1, %xmm1
	vmovsd	144(%rdi), %xmm2
	vsubsd	-80(%rdi), %xmm2, %xmm2
	vandpd	Labsmask(%rip), %xmm2, %xmm2
	vmaxsd	Leta(%rip), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm1, %xmm2
	vmovsd	Lc085(%rip), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vdivsd	Lc01d(%rip), %xmm3, %xmm3
	vminsd	Lone(%rip), %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vmaxsd	%xmm4, %xmm3, %xmm3
	vmovsd	40(%rdi), %xmm5
	vmulsd	32(%rdi), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm1, %xmm5
	vmovsd	Lc075(%rip), %xmm6
	vsubsd	%xmm5, %xmm6, %xmm6
	vmulsd	Ltwo(%rip), %xmm6, %xmm6
	vminsd	Lone(%rip), %xmm6, %xmm6
	vmaxsd	%xmm3, %xmm6, %xmm6
	vmovsd	64(%rdi), %xmm7
	vmovsd	8(%rdi), %xmm8
	vmovsd	Lone(%rip), %xmm0
	vucomisd	%xmm7, %xmm8
	jbe	1f
	vmovapd	%xmm6, %xmm0
1:
	ret

/* recon: rdi = cell ptr, xmm0 = f, rsi = out (7 doubles), edx = 0 plus / 1 minus */
.Lrecon:
	vmovsd	Lone(%rip), %xmm6
	vsubsd	%xmm0, %xmm6, %xmm6
	vmovsd	%xmm6, -8(%rsp)
	movl	$7, %ecx
1:
	vmovsd	-112(%rdi), %xmm1
	vmovsd	-56(%rdi), %xmm2
	vmovsd	(%rdi), %xmm3
	vmovsd	56(%rdi), %xmm4
	vmovsd	112(%rdi), %xmm5
	/* beta1 */
	vaddsd	%xmm2, %xmm2, %xmm6
	vsubsd	%xmm6, %xmm1, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm6, %xmm8
	vsubsd	%xmm8, %xmm1, %xmm8
	vmulsd	Lc3(%rip), %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	Lc1312(%rip), %xmm7, %xmm7
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	Lc025(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm10
	/* beta2 */
	vaddsd	%xmm3, %xmm3, %xmm6
	vsubsd	%xmm6, %xmm2, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vsubsd	%xmm4, %xmm2, %xmm8
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	Lc1312(%rip), %xmm7, %xmm7
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	Lc025(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm11
	/* beta3 */
	vaddsd	%xmm4, %xmm4, %xmm6
	vsubsd	%xmm6, %xmm3, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm6, %xmm8
	vmulsd	Lc3(%rip), %xmm3, %xmm9
	vsubsd	%xmm8, %xmm9, %xmm8
	vaddsd	%xmm5, %xmm8, %xmm8
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	Lc1312(%rip), %xmm7, %xmm7
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	Lc025(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm12
	/* tau */
	vsubsd	%xmm12, %xmm10, %xmm6
	vandpd	Labsmask(%rip), %xmm6, %xmm6
	vaddsd	Leps36(%rip), %xmm10, %xmm7
	vdivsd	%xmm7, %xmm6, %xmm7
	vaddsd	Lone(%rip), %xmm7, %xmm7
	vaddsd	Leps36(%rip), %xmm11, %xmm8
	vdivsd	%xmm8, %xmm6, %xmm8
	vaddsd	Lone(%rip), %xmm8, %xmm8
	vaddsd	Leps36(%rip), %xmm12, %xmm9
	vdivsd	%xmm9, %xmm6, %xmm9
	vaddsd	Lone(%rip), %xmm9, %xmm9
	/* plus weights */
	vmulsd	Lc01(%rip), %xmm7, %xmm10
	vmulsd	Lc06(%rip), %xmm8, %xmm11
	vmulsd	Lc03(%rip), %xmm9, %xmm12
	vaddsd	%xmm11, %xmm10, %xmm13
	vaddsd	%xmm12, %xmm13, %xmm13
	/* P1 */
	vmulsd	Lc13(%rip), %xmm1, %xmm14
	vmulsd	Lc76(%rip), %xmm2, %xmm15
	vsubsd	%xmm15, %xmm14, %xmm14
	vmulsd	Lc116(%rip), %xmm3, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm10, %xmm14, %xmm14
	/* P2 */
	vmulsd	Lc56(%rip), %xmm3, %xmm15
	vmulsd	Lc16(%rip), %xmm2, %xmm6
	vsubsd	%xmm6, %xmm15, %xmm15
	vmulsd	Lc13(%rip), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vmulsd	%xmm11, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14
	/* P3 */
	vmulsd	Lc13(%rip), %xmm3, %xmm15
	vmulsd	Lc56(%rip), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vmulsd	Lc16(%rip), %xmm5, %xmm6
	vsubsd	%xmm6, %xmm15, %xmm15
	vmulsd	%xmm12, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14
	vdivsd	%xmm13, %xmm14, %xmm14
	vmulsd	%xmm0, %xmm14, %xmm14
	vmulsd	-8(%rsp), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm14, %xmm14
	/* minus weights */
	vmulsd	Lc03(%rip), %xmm7, %xmm10
	vmulsd	Lc06(%rip), %xmm8, %xmm11
	vmulsd	Lc01(%rip), %xmm9, %xmm12
	vaddsd	%xmm11, %xmm10, %xmm13
	vaddsd	%xmm12, %xmm13, %xmm13
	/* M1 */
	vmulsd	Lc56(%rip), %xmm2, %xmm15
	vmulsd	Lc16(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm15, %xmm15
	vmulsd	Lc13(%rip), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vmulsd	%xmm10, %xmm15, %xmm10
	/* M2 */
	vmulsd	Lc13(%rip), %xmm2, %xmm15
	vmulsd	Lc56(%rip), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vmulsd	Lc16(%rip), %xmm4, %xmm6
	vsubsd	%xmm6, %xmm15, %xmm15
	vmulsd	%xmm11, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm10, %xmm10
	/* M3 */
	vmulsd	Lc116(%rip), %xmm3, %xmm15
	vmulsd	Lc76(%rip), %xmm4, %xmm6
	vsubsd	%xmm6, %xmm15, %xmm15
	vmulsd	Lc13(%rip), %xmm5, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vmulsd	%xmm12, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm10, %xmm10
	vdivsd	%xmm13, %xmm10, %xmm10
	vmulsd	%xmm0, %xmm10, %xmm10
	vmulsd	-8(%rsp), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm10, %xmm10
	/* monotonicity check */
	vsubsd	%xmm3, %xmm14, %xmm6
	vsubsd	%xmm10, %xmm3, %xmm15
	vmulsd	%xmm15, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vmovapd	%xmm3, %xmm1
	vucomisd	%xmm7, %xmm6
	jbe	2f
	vmovapd	%xmm14, %xmm1
	testl	%edx, %edx
	jz	2f
	vmovapd	%xmm10, %xmm1
2:
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decl	%ecx
	jnz	1b
	ret

	.size	ni_faceflux, .-ni_faceflux

	.section .rodata
	.balign 16
Labsmask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
Lone:	.double 1.0
Ltwo:	.double 2.0
Lhalf:	.double 0.5
Lc3:	.double 3.0
Lc025:	.double 0.25
Lc01:	.double 0.1
Lc03:	.double 0.3
Lc06:	.double 0.6
Lc13:	.double 0.3333333333333333
Lc16:	.double 0.16666666666666666
Lc56:	.double 0.8333333333333334
Lc76:	.double 1.1666666666666667
Lc116:	.double 1.8333333333333333
Lc1312:	.double 1.0833333333333333
Leps36:	.double 1e-36
Leta:	.double 1e-99
Lc085:	.double 0.85
Lc075:	.double 0.75
Lc01d:	.quad	0x3FB9999999999998

	.section .note.GNU-stack,"",@progbits
