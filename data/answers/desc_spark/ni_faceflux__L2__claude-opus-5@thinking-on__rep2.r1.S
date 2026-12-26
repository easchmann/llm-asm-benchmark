/* ni_faceflux: x86-64 SysV, SSE2 scalar double
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 *   rdi = n      rsi = q     rdx = shock   rcx = hybrid
 *   xmm0 = tiny  xmm1 = smalldens  xmm2 = smallpres  xmm3 = cvisc
 *   r8  = flux
 */

	.equ	S_n,      -8
	.equ	S_q,      -16
	.equ	S_shock,  -24
	.equ	S_hyb,    -32
	.equ	S_tiny,   -40
	.equ	S_sdens,  -48
	.equ	S_spres,  -56
	.equ	S_cvisc,  -64
	.equ	S_flux,   -72
	.equ	S_fl,     -80
	.equ	S_1mfl,   -88
	.equ	S_SL,     -96
	.equ	S_SR,     -104
	.equ	S_qst,    -112
	.equ	S_pst,    -120
	.equ	S_EL,     -128
	.equ	S_ER,     -136
	.equ	VL,       -224		/* 7 doubles */
	.equ	VR,       -288		/* 7 doubles */
	.equ	FXL,      -336		/* 5 doubles */
	.equ	FXR,      -384
	.equ	UUL,      -432
	.equ	UUR,      -480
	.equ	USS,      -528
	.equ	RES,      -576
	.equ	BUF0,     -704		/* 14 doubles */
	.equ	BUF1,     -832		/* 14 doubles */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$896, %rsp

	movq	%rdi, S_n(%rbp)
	movq	%rsi, S_q(%rbp)
	movq	%rdx, S_shock(%rbp)
	movq	%rcx, S_hyb(%rbp)
	movsd	%xmm0, S_tiny(%rbp)
	movsd	%xmm1, S_sdens(%rbp)
	movsd	%xmm2, S_spres(%rbp)
	movsd	%xmm3, S_cvisc(%rbp)
	movq	%r8, S_flux(%rbp)

/* reconstruct cell -1 into BUF0 ; q + 7*( -1+3 )*8 = q + 112 */
	leaq	BUF0(%rbp), %r14
	leaq	BUF1(%rbp), %r15
	leaq	112(%rsi), %r10
	movq	%r14, %rdi
	call	.Lrecon

	movq	S_q(%rbp), %r13
	addq	$168, %r13		/* -> cell 0 */
	movq	S_flux(%rbp), %r12
	xorl	%ebx, %ebx		/* face index f */

/* =========================== face loop ============================= */
.Lface:
	movq	%r13, %r10
	movq	%r15, %rdi
	call	.Lrecon			/* cell f -> BUF(B) */

/* ---- left state  V_L = q+ of cell f-1  (buffer r14, offset 0)  ---- */
	movsd	0(%r14), %xmm0
	maxsd	S_sdens(%rbp), %xmm0
	movsd	%xmm0, VL+0(%rbp)
	movsd	8(%r14), %xmm0
	movsd	%xmm0, VL+8(%rbp)
	movsd	16(%r14), %xmm0
	movsd	%xmm0, VL+16(%rbp)
	movsd	24(%r14), %xmm0
	movsd	%xmm0, VL+24(%rbp)
	movsd	32(%r14), %xmm0
	maxsd	S_spres(%rbp), %xmm0
	movsd	%xmm0, VL+32(%rbp)
	movsd	40(%r14), %xmm0
	movsd	%xmm0, VL+40(%rbp)
	movsd	48(%r14), %xmm0
	movsd	%xmm0, VL+48(%rbp)

/* ---- right state V_R = q- of cell f  (buffer r15, offset 56)  ----- */
	movsd	56(%r15), %xmm0
	maxsd	S_sdens(%rbp), %xmm0
	movsd	%xmm0, VR+0(%rbp)
	movsd	64(%r15), %xmm0
	movsd	%xmm0, VR+8(%rbp)
	movsd	72(%r15), %xmm0
	movsd	%xmm0, VR+16(%rbp)
	movsd	80(%r15), %xmm0
	movsd	%xmm0, VR+24(%rbp)
	movsd	88(%r15), %xmm0
	maxsd	S_spres(%rbp), %xmm0
	movsd	%xmm0, VR+32(%rbp)
	movsd	96(%r15), %xmm0
	movsd	%xmm0, VR+40(%rbp)
	movsd	104(%r15), %xmm0
	movsd	%xmm0, VR+48(%rbp)

/* ---- degenerate state test ---------------------------------------- */
	xorpd	%xmm6, %xmm6
	movsd	S_tiny(%rbp), %xmm7
	movsd	VL+0(%rbp), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Ldg1
	comisd	%xmm7, %xmm0
	jb	.Lzero
.Ldg1:
	movsd	VL+32(%rbp), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Ldg2
	comisd	%xmm7, %xmm0
	jb	.Lzero
.Ldg2:
	movsd	VR+0(%rbp), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Ldg3
	comisd	%xmm7, %xmm0
	jb	.Lzero
.Ldg3:
	movsd	VR+32(%rbp), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Ldg4
	comisd	%xmm7, %xmm0
	jb	.Lzero
.Ldg4:

/* ---- sound speeds and signal speeds ------------------------------- */
	movsd	VL+40(%rbp), %xmm0
	mulsd	VL+32(%rbp), %xmm0
	divsd	VL+0(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0			/* cL */
	movsd	VR+40(%rbp), %xmm1
	mulsd	VR+32(%rbp), %xmm1
	divsd	VR+0(%rbp), %xmm1
	sqrtsd	%xmm1, %xmm1			/* cR */

	movsd	VL+8(%rbp), %xmm2
	subsd	%xmm0, %xmm2
	movsd	VR+8(%rbp), %xmm3
	subsd	%xmm1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	%xmm2, S_SL(%rbp)
	movsd	VL+8(%rbp), %xmm2
	addsd	%xmm0, %xmm2
	movsd	VR+8(%rbp), %xmm3
	addsd	%xmm1, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm2, S_SR(%rbp)

/* ---- E_L, F_L, U_L ------------------------------------------------- */
	movsd	.LChalf(%rip), %xmm0
	mulsd	VL+0(%rbp), %xmm0
	movsd	VL+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	VL+16(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	VL+24(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm0
	addsd	VL+48(%rbp), %xmm0
	movsd	%xmm0, S_EL(%rbp)

	movsd	VL+0(%rbp), %xmm1
	mulsd	VL+8(%rbp), %xmm1		/* m = rho*u */
	movsd	%xmm1, FXL+0(%rbp)
	movapd	%xmm1, %xmm2
	mulsd	VL+8(%rbp), %xmm2
	addsd	VL+32(%rbp), %xmm2
	movsd	%xmm2, FXL+8(%rbp)
	movapd	%xmm1, %xmm2
	mulsd	VL+16(%rbp), %xmm2
	movsd	%xmm2, FXL+16(%rbp)
	movapd	%xmm1, %xmm2
	mulsd	VL+24(%rbp), %xmm2
	movsd	%xmm2, FXL+24(%rbp)
	movsd	S_EL(%rbp), %xmm2
	addsd	VL+32(%rbp), %xmm2
	mulsd	VL+8(%rbp), %xmm2
	movsd	%xmm2, FXL+32(%rbp)

	movsd	VL+0(%rbp), %xmm2
	movsd	%xmm2, UUL+0(%rbp)
	movsd	%xmm1, UUL+8(%rbp)
	movsd	VL+0(%rbp), %xmm2
	mulsd	VL+16(%rbp), %xmm2
	movsd	%xmm2, UUL+16(%rbp)
	movsd	VL+0(%rbp), %xmm2
	mulsd	VL+24(%rbp), %xmm2
	movsd	%xmm2, UUL+24(%rbp)
	movsd	S_EL(%rbp), %xmm2
	movsd	%xmm2, UUL+32(%rbp)

/* ---- E_R, F_R, U_R ------------------------------------------------- */
	movsd	.LChalf(%rip), %xmm0
	mulsd	VR+0(%rbp), %xmm0
	movsd	VR+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	VR+16(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	VR+24(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm0
	addsd	VR+48(%rbp), %xmm0
	movsd	%xmm0, S_ER(%rbp)

	movsd	VR+0(%rbp), %xmm1
	mulsd	VR+8(%rbp), %xmm1
	movsd	%xmm1, FXR+0(%rbp)
	movapd	%xmm1, %xmm2
	mulsd	VR+8(%rbp), %xmm2
	addsd	VR+32(%rbp), %xmm2
	movsd	%xmm2, FXR+8(%rbp)
	movapd	%xmm1, %xmm2
	mulsd	VR+16(%rbp), %xmm2
	movsd	%xmm2, FXR+16(%rbp)
	movapd	%xmm1, %xmm2
	mulsd	VR+24(%rbp), %xmm2
	movsd	%xmm2, FXR+24(%rbp)
	movsd	S_ER(%rbp), %xmm2
	addsd	VR+32(%rbp), %xmm2
	mulsd	VR+8(%rbp), %xmm2
	movsd	%xmm2, FXR+32(%rbp)

	movsd	VR+0(%rbp), %xmm2
	movsd	%xmm2, UUR+0(%rbp)
	movsd	%xmm1, UUR+8(%rbp)
	movsd	VR+0(%rbp), %xmm2
	mulsd	VR+16(%rbp), %xmm2
	movsd	%xmm2, UUR+16(%rbp)
	movsd	VR+0(%rbp), %xmm2
	mulsd	VR+24(%rbp), %xmm2
	movsd	%xmm2, UUR+24(%rbp)
	movsd	S_ER(%rbp), %xmm2
	movsd	%xmm2, UUR+32(%rbp)

/* ---- choose solver ------------------------------------------------- */
	movq	S_hyb(%rbp), %rax
	testq	%rax, %rax
	jz	.Lhllc
	movq	S_shock(%rbp), %rax
	movq	(%rax,%rbx,8), %rcx		/* shock[f]   (cell f-1) */
	orq	8(%rax,%rbx,8), %rcx		/* shock[f+1] (cell f)   */
	jz	.Lhllc

/* ---- hybrid HLL ---------------------------------------------------- */
	xorpd	%xmm7, %xmm7
	movsd	S_SL(%rbp), %xmm0
	comisd	%xmm7, %xmm0
	ja	.LcpFL
	movsd	S_SR(%rbp), %xmm1
	comisd	%xmm7, %xmm1
	jb	.LcpFR
	movsd	S_SR(%rbp), %xmm1
	movsd	S_SL(%rbp), %xmm0
	movapd	%xmm1, %xmm2
	subsd	%xmm0, %xmm2			/* SR-SL */
	movapd	%xmm1, %xmm3
	mulsd	%xmm0, %xmm3			/* SR*SL */
	xorl	%eax, %eax
.Lhllp:
	movsd	FXL(%rbp,%rax), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	FXR(%rbp,%rax), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	movsd	UUR(%rbp,%rax), %xmm5
	subsd	UUL(%rbp,%rax), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	divsd	%xmm2, %xmm4
	movsd	%xmm4, RES(%rbp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhllp
	jmp	.Lvisc

/* ---- HLLC ---------------------------------------------------------- */
.Lhllc:
	xorpd	%xmm7, %xmm7
	movsd	S_SL(%rbp), %xmm0
	comisd	%xmm7, %xmm0
	jae	.LcpFL

	movsd	S_SR(%rbp), %xmm1
	subsd	VR+8(%rbp), %xmm1		/* N_R */
	movsd	S_SL(%rbp), %xmm2
	subsd	VL+8(%rbp), %xmm2		/* N_L */
	movsd	VR+0(%rbp), %xmm3
	mulsd	%xmm1, %xmm3			/* rhoR*N_R */
	movsd	VL+0(%rbp), %xmm4
	mulsd	%xmm2, %xmm4			/* rhoL*N_L */
	movapd	%xmm3, %xmm5
	mulsd	VR+8(%rbp), %xmm5
	movapd	%xmm4, %xmm6
	mulsd	VL+8(%rbp), %xmm6
	subsd	%xmm6, %xmm5
	addsd	VL+32(%rbp), %xmm5
	subsd	VR+32(%rbp), %xmm5
	movapd	%xmm3, %xmm6
	subsd	%xmm4, %xmm6
	divsd	%xmm6, %xmm5			/* q* */
	movsd	%xmm5, S_qst(%rbp)
	movapd	%xmm5, %xmm6
	subsd	VL+8(%rbp), %xmm6
	mulsd	%xmm4, %xmm6
	addsd	VL+32(%rbp), %xmm6		/* p* */
	movsd	%xmm6, S_pst(%rbp)

	comisd	%xmm7, %xmm5
	jb	.Lhllcr

/* left star region */
	movsd	S_SL(%rbp), %xmm8
	subsd	%xmm5, %xmm8			/* D_L */
	movapd	%xmm4, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+0(%rbp)
	mulsd	%xmm5, %xmm9
	movsd	%xmm9, USS+8(%rbp)
	movsd	VL+0(%rbp), %xmm9
	mulsd	VL+16(%rbp), %xmm9
	mulsd	%xmm2, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+16(%rbp)
	movsd	VL+0(%rbp), %xmm9
	mulsd	VL+24(%rbp), %xmm9
	mulsd	%xmm2, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+24(%rbp)
	movsd	S_EL(%rbp), %xmm9
	mulsd	%xmm2, %xmm9
	movsd	S_pst(%rbp), %xmm10
	mulsd	%xmm5, %xmm10
	addsd	%xmm10, %xmm9
	movsd	VL+32(%rbp), %xmm10
	mulsd	VL+8(%rbp), %xmm10
	subsd	%xmm10, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+32(%rbp)
	movsd	S_SL(%rbp), %xmm0
	xorl	%eax, %eax
.Lslp:
	movsd	USS(%rbp,%rax), %xmm1
	subsd	UUL(%rbp,%rax), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FXL(%rbp,%rax), %xmm1
	movsd	%xmm1, RES(%rbp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lslp
	jmp	.Lvisc

/* right star region */
.Lhllcr:
	movsd	S_SR(%rbp), %xmm0
	comisd	%xmm7, %xmm0
	jb	.LcpFR
	movsd	S_SR(%rbp), %xmm8
	subsd	%xmm5, %xmm8			/* D_R */
	movapd	%xmm3, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+0(%rbp)
	mulsd	%xmm5, %xmm9
	movsd	%xmm9, USS+8(%rbp)
	movsd	VR+0(%rbp), %xmm9
	mulsd	VR+16(%rbp), %xmm9
	mulsd	%xmm1, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+16(%rbp)
	movsd	VR+0(%rbp), %xmm9
	mulsd	VR+24(%rbp), %xmm9
	mulsd	%xmm1, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+24(%rbp)
	movsd	S_ER(%rbp), %xmm9
	mulsd	%xmm1, %xmm9
	movsd	S_pst(%rbp), %xmm10
	mulsd	%xmm5, %xmm10
	addsd	%xmm10, %xmm9
	movsd	VR+32(%rbp), %xmm10
	mulsd	VR+8(%rbp), %xmm10
	subsd	%xmm10, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, USS+32(%rbp)
	movsd	S_SR(%rbp), %xmm0
	xorl	%eax, %eax
.Lsrp:
	movsd	USS(%rbp,%rax), %xmm1
	subsd	UUR(%rbp,%rax), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FXR(%rbp,%rax), %xmm1
	movsd	%xmm1, RES(%rbp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lsrp
	jmp	.Lvisc

.LcpFL:
	xorl	%eax, %eax
.LcpFLp:
	movsd	FXL(%rbp,%rax), %xmm0
	movsd	%xmm0, RES(%rbp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.LcpFLp
	jmp	.Lvisc

.LcpFR:
	xorl	%eax, %eax
.LcpFRp:
	movsd	FXR(%rbp,%rax), %xmm0
	movsd	%xmm0, RES(%rbp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.LcpFRp
	jmp	.Lvisc

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, RES+0(%rbp)
	movsd	%xmm0, RES+8(%rbp)
	movsd	%xmm0, RES+16(%rbp)
	movsd	%xmm0, RES+24(%rbp)
	movsd	%xmm0, RES+32(%rbp)

/* ---- artificial viscosity (unreconstructed cells f-1, f) ---------- */
.Lvisc:
	movsd	-48(%r13), %xmm0		/* u_A */
	subsd	8(%r13), %xmm0			/* u_A - u_B */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	S_cvisc(%rbp), %xmm0		/* nu */

	movsd	-56(%r13), %xmm2
	subsd	0(%r13), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	RES+0(%rbp), %xmm2
	movsd	%xmm2, 0(%r12)

	movsd	-56(%r13), %xmm2
	mulsd	-48(%r13), %xmm2
	movsd	0(%r13), %xmm3
	mulsd	8(%r13), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	RES+8(%rbp), %xmm2
	movsd	%xmm2, 8(%r12)

	movsd	-56(%r13), %xmm2
	mulsd	-40(%r13), %xmm2
	movsd	0(%r13), %xmm3
	mulsd	16(%r13), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	RES+16(%rbp), %xmm2
	movsd	%xmm2, 16(%r12)

	movsd	-56(%r13), %xmm2
	mulsd	-32(%r13), %xmm2
	movsd	0(%r13), %xmm3
	mulsd	24(%r13), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	RES+24(%rbp), %xmm2
	movsd	%xmm2, 24(%r12)

	movsd	.LChalf(%rip), %xmm2
	mulsd	-56(%r13), %xmm2
	movsd	-48(%r13), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	-40(%r13), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	-32(%r13), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	-8(%r13), %xmm2			/* E_A */
	movsd	.LChalf(%rip), %xmm5
	mulsd	0(%r13), %xmm5
	movsd	8(%r13), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%r13), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%r13), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	%xmm3, %xmm5
	addsd	48(%r13), %xmm5			/* E_B */
	subsd	%xmm5, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	RES+32(%rbp), %xmm2
	movsd	%xmm2, 32(%r12)

/* ---- loop tail ----------------------------------------------------- */
	addq	$56, %r13
	addq	$40, %r12
	movq	%r14, %rax
	movq	%r15, %r14
	movq	%rax, %r15
	incq	%rbx
	cmpq	S_n(%rbp), %rbx
	jle	.Lface

	addq	$896, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

/* ===================================================================
 * .Lrecon : WENO reconstruction of one cell.
 *   in : %r10 = &q[7*(C+3)] , %rdi = 14-double output buffer
 *        buffer[0..6]  = q+ , buffer[7..13] = q-
 *   clobbers rax, rdi, r10, all xmm ; preserves rbx, r12-r15, rbp
 * =================================================================== */
.Lrecon:
	/* ---- flattening coefficient ---- */
	movsd	88(%r10), %xmm0			/* p_{C+1} */
	subsd	-24(%r10), %xmm0		/* p_{C-1} */
	andpd	.LCabs(%rip), %xmm0		/* dp */
	movsd	144(%r10), %xmm1		/* p_{C+2} */
	subsd	-80(%r10), %xmm1		/* p_{C-2} */
	andpd	.LCabs(%rip), %xmm1
	maxsd	.LCeta(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* b */
	movsd	40(%r10), %xmm3
	mulsd	32(%r10), %xmm3			/* gamma*p */
	divsd	%xmm3, %xmm0			/* Z */
	movsd	.LC085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.LCd10(%rip), %xmm5
	minsd	.LCone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5			/* a */
	movsd	64(%r10), %xmm6			/* u_{C+1} */
	comisd	8(%r10), %xmm6			/* ? u_C */
	jae	.Lflat1
	movsd	.LC075(%rip), %xmm7
	subsd	%xmm0, %xmm7
	mulsd	.LCtwo(%rip), %xmm7		/* /(0.75-0.25) */
	minsd	.LCone(%rip), %xmm7
	maxsd	%xmm7, %xmm5
	jmp	.Lflat2
.Lflat1:
	movsd	.LCone(%rip), %xmm5
.Lflat2:
	movsd	%xmm5, S_fl(%rbp)
	movsd	.LCone(%rip), %xmm6
	subsd	%xmm5, %xmm6
	movsd	%xmm6, S_1mfl(%rbp)

	xorl	%eax, %eax
.Lvar:
	movsd	-112(%r10,%rax), %xmm0		/* a = q_{-2} */
	movsd	-56(%r10,%rax), %xmm1		/* b = q_{-1} */
	movsd	0(%r10,%rax), %xmm2		/* c = q_{0}  */
	movsd	56(%r10,%rax), %xmm3		/* d = q_{+1} */
	movsd	112(%r10,%rax), %xmm4		/* e = q_{+2} */

	/* beta1 */
	movapd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC13_12(%rip), %xmm6
	movapd	%xmm1, %xmm7
	mulsd	.LCfour(%rip), %xmm7
	movapd	%xmm0, %xmm8
	subsd	%xmm7, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	.LCthree(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LCquart(%rip), %xmm8
	addsd	%xmm8, %xmm6			/* beta1 */

	/* beta2 */
	movapd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7
	movapd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LC13_12(%rip), %xmm8
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LCquart(%rip), %xmm9
	addsd	%xmm9, %xmm8			/* beta2 */

	/* beta3 */
	movapd	%xmm3, %xmm9
	addsd	%xmm9, %xmm9
	movapd	%xmm2, %xmm10
	subsd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.LC13_12(%rip), %xmm10
	movapd	%xmm2, %xmm11
	mulsd	.LCthree(%rip), %xmm11
	movapd	%xmm3, %xmm12
	mulsd	.LCfour(%rip), %xmm12
	subsd	%xmm12, %xmm11
	addsd	%xmm4, %xmm11
	mulsd	%xmm11, %xmm11
	mulsd	.LCquart(%rip), %xmm11
	addsd	%xmm11, %xmm10			/* beta3 */

	/* tau5 */
	movapd	%xmm6, %xmm11
	subsd	%xmm10, %xmm11
	andpd	.LCabs(%rip), %xmm11

	movsd	.LCe36(%rip), %xmm12
	addsd	%xmm12, %xmm6
	addsd	%xmm12, %xmm8
	addsd	%xmm12, %xmm10
	movapd	%xmm11, %xmm13
	divsd	%xmm6, %xmm13
	addsd	.LCone(%rip), %xmm13		/* r1 */
	movapd	%xmm11, %xmm14
	divsd	%xmm8, %xmm14
	addsd	.LCone(%rip), %xmm14		/* r2 */
	divsd	%xmm10, %xmm11
	addsd	.LCone(%rip), %xmm11		/* r3 */

	/* ---------------- plus side ---------------- */
	movapd	%xmm13, %xmm5
	mulsd	.LC01(%rip), %xmm5
	movapd	%xmm14, %xmm6
	mulsd	.LC06(%rip), %xmm6
	movapd	%xmm11, %xmm7
	mulsd	.LC03(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	/* P1 */
	movapd	%xmm0, %xmm9
	mulsd	.LC1_3(%rip), %xmm9
	movapd	%xmm1, %xmm10
	mulsd	.LC7_6(%rip), %xmm10
	subsd	%xmm10, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC11_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm5
	/* P2 */
	movapd	%xmm1, %xmm9
	mulsd	.LCm1_6(%rip), %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC1_3(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm6
	/* P3 */
	movapd	%xmm2, %xmm9
	mulsd	.LC1_3(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm4, %xmm10
	mulsd	.LC1_6(%rip), %xmm10
	subsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	mulsd	S_fl(%rbp), %xmm5
	movapd	%xmm2, %xmm9
	mulsd	S_1mfl(%rbp), %xmm9
	addsd	%xmm9, %xmm5
	movapd	%xmm5, %xmm15			/* q+ */

	/* ---------------- minus side ---------------- */
	movapd	%xmm13, %xmm5
	mulsd	.LC03(%rip), %xmm5
	movapd	%xmm14, %xmm6
	mulsd	.LC06(%rip), %xmm6
	movapd	%xmm11, %xmm7
	mulsd	.LC01(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	/* M1 */
	movapd	%xmm0, %xmm9
	mulsd	.LCm1_6(%rip), %xmm9
	movapd	%xmm1, %xmm10
	mulsd	.LC5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC1_3(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm5
	/* M2 */
	movapd	%xmm1, %xmm9
	mulsd	.LC1_3(%rip), %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC1_6(%rip), %xmm10
	subsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm6
	/* M3 */
	movapd	%xmm2, %xmm9
	mulsd	.LC11_6(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC7_6(%rip), %xmm10
	subsd	%xmm10, %xmm9
	movapd	%xmm4, %xmm10
	mulsd	.LC1_3(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm9, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	mulsd	S_fl(%rbp), %xmm5
	movapd	%xmm2, %xmm9
	mulsd	S_1mfl(%rbp), %xmm9
	addsd	%xmm9, %xmm5			/* q- */

	/* monotonicity */
	movapd	%xmm15, %xmm6
	subsd	%xmm2, %xmm6
	movapd	%xmm2, %xmm7
	subsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm6
	xorpd	%xmm8, %xmm8
	comisd	%xmm8, %xmm6
	ja	.Lkeep
	movapd	%xmm2, %xmm15
	movapd	%xmm2, %xmm5
.Lkeep:
	movsd	%xmm15, 0(%rdi,%rax)
	movsd	%xmm5, 56(%rdi,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.Lvar
	ret

	.size	ni_faceflux, .-ni_faceflux

/* =========================== constants ============================= */
	.section	.rodata
	.align	16
.LCabs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:	.quad	0x3ff0000000000000	/*  1.0      */
.LCtwo:	.quad	0x4000000000000000	/*  2.0      */
.LCthree:
	.quad	0x4008000000000000	/*  3.0      */
.LCfour:
	.quad	0x4010000000000000	/*  4.0      */
.LChalf:
	.quad	0x3fe0000000000000	/*  0.5      */
.LCquart:
	.quad	0x3fd0000000000000	/*  0.25     */
.LC075:	.quad	0x3fe8000000000000	/*  0.75     */
.LC085:	.quad	0x3feb333333333333	/*  0.85     */
.LCd10:	.quad	0x3fb9999999999998	/*  0.85-0.75 (exact) */
.LC01:	.quad	0x3fb999999999999a	/*  0.1      */
.LC03:	.quad	0x3fd3333333333333	/*  0.3      */
.LC06:	.quad	0x3fe3333333333333	/*  0.6      */
.LC1_3:	.quad	0x3fd5555555555555	/*  1/3      */
.LC1_6:	.quad	0x3fc5555555555555	/*  1/6      */
.LCm1_6:
	.quad	0xbfc5555555555555	/* -1/6      */
.LC5_6:	.quad	0x3feaaaaaaaaaaaab	/*  5/6      */
.LC7_6:	.quad	0x3ff2aaaaaaaaaaab	/*  7/6      */
.LC11_6:
	.quad	0x3ffd555555555555	/* 11/6      */
.LC13_12:
	.quad	0x3ff1555555555555	/* 13/12     */
.LCeta:	.double	1e-99
.LCe36:	.double	1e-36
	.section	.note.GNU-stack,"",@progbits
