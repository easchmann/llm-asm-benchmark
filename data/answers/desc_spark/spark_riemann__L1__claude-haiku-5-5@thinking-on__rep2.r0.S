/* spark_riemann: HLLE/HLLC Riemann solver fluxes for SPARK-style states.
 * System V AMD64 ABI, GNU as (AT&T syntax). Scalar SSE2 only; no calls.
 *
 * Arguments:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * Register use in the loop:
 *   r12 = n          rbx = face index f
 *   r13 = qp + 56*f  (left state, cell f-1)
 *   r14 = qm + 56*(f+1) (right state, cell f)
 *   r15 = shock + 8*f  (0(%r15) = shock of cell f-1, 8(%r15) = shock of cell f)
 *   rbp = flux + 40*f
 *   r11 = hybrid     xmm15 = 0.0
 */

	.equ O_TINY, 0
	.equ O_CL,   8
	.equ O_CR,   16
	.equ O_SL,   24
	.equ O_SR,   32
	.equ O_EL,   40
	.equ O_ER,   48
	.equ O_UL,   56      /* 5 doubles: 56..88  */
	.equ O_UR,   96      /* 5 doubles: 96..128 */
	.equ O_FL,   136     /* 5 doubles: 136..168 */
	.equ O_FR,   176     /* 5 doubles: 176..208 */
	.equ O_FO,   216     /* 5 doubles: 216..248 */
	.equ O_QS,   256
	.equ O_PS,   264
	.equ O_DD,   272
	.equ O_SRSL, 280
	.equ O_DEN,  288
	.equ O_US,   296     /* 5 doubles: 296..328 */
	.equ FRAME,  344

	/* Compute the 5 conserved and 5 flux components (and energy) of one side.
	 * kb = base register of the 7-double state, uo/fo = U/F slot bases, eo = E slot */
	.macro FSTATE kb, uo, fo, eo
	movsd 8(\kb), %xmm0
	mulsd %xmm0, %xmm0              /* u*u */
	movsd 16(\kb), %xmm1
	mulsd %xmm1, %xmm1              /* v*v */
	addsd %xmm1, %xmm0
	movsd 24(\kb), %xmm1
	mulsd %xmm1, %xmm1              /* w*w */
	addsd %xmm1, %xmm0              /* u^2+v^2+w^2 */
	movsd 0(\kb), %xmm1
	mulsd .LHALF(%rip), %xmm1       /* 0.5*rho */
	mulsd %xmm1, %xmm0              /* 0.5*rho*(u^2+v^2+w^2) */
	addsd 48(\kb), %xmm0            /* + re -> E */
	movsd %xmm0, \eo(%rsp)

	movsd 0(\kb), %xmm1             /* rho */
	movsd %xmm1, \uo+0(%rsp)        /* U0 = rho */
	mulsd 8(\kb), %xmm1             /* rho*u */
	movsd %xmm1, \uo+8(%rsp)        /* U1 = rho*u */
	movsd 0(\kb), %xmm2
	mulsd 16(\kb), %xmm2            /* rho*v */
	movsd %xmm2, \uo+16(%rsp)       /* U2 */
	movsd 0(\kb), %xmm3
	mulsd 24(\kb), %xmm3            /* rho*w */
	movsd %xmm3, \uo+24(%rsp)       /* U3 */
	movsd %xmm0, \uo+32(%rsp)       /* U4 = E */

	movsd %xmm1, \fo+0(%rsp)        /* F0 = rho*u */
	movapd %xmm1, %xmm4
	mulsd 8(\kb), %xmm4             /* rho*u*u */
	addsd 32(\kb), %xmm4            /* + p */
	movsd %xmm4, \fo+8(%rsp)
	movapd %xmm1, %xmm4
	mulsd 16(\kb), %xmm4            /* rho*u*v */
	movsd %xmm4, \fo+16(%rsp)
	movapd %xmm1, %xmm4
	mulsd 24(\kb), %xmm4            /* rho*u*w */
	movsd %xmm4, \fo+24(%rsp)
	movsd %xmm0, %xmm4
	addsd 32(\kb), %xmm4            /* E + p */
	mulsd 8(\kb), %xmm4             /* (E+p)*u */
	movsd %xmm4, \fo+32(%rsp)
	.endm

	/* Copy 5 doubles from frame offset \off to flux at rbp */
	.macro STOREF off
	mov \off+0(%rsp), %rax
	mov %rax, 0(%rbp)
	mov \off+8(%rsp), %rax
	mov %rax, 8(%rbp)
	mov \off+16(%rsp), %rax
	mov %rax, 16(%rbp)
	mov \off+24(%rsp), %rax
	mov %rax, 24(%rbp)
	mov \off+32(%rsp), %rax
	mov %rax, 32(%rbp)
	.endm

	/* HLLE component c */
	.macro HLLE_C c
	movsd O_SR(%rsp), %xmm2
	mulsd O_FL+8*\c(%rsp), %xmm2    /* SR*F_L */
	movsd O_SL(%rsp), %xmm3
	mulsd O_FR+8*\c(%rsp), %xmm3    /* SL*F_R */
	subsd %xmm3, %xmm2
	movsd O_UR+8*\c(%rsp), %xmm4
	subsd O_UL+8*\c(%rsp), %xmm4    /* U_R - U_L */
	mulsd O_SRSL(%rsp), %xmm4       /* SR*SL*(U_R-U_L) */
	addsd %xmm4, %xmm2
	divsd O_DEN(%rsp), %xmm2
	movsd %xmm2, O_FO+8*\c(%rsp)
	.endm

	/* HLLC flux component c: F = F_K + S*(Us - U_K) */
	.macro HFC uo, fo, so, c
	movsd O_US+8*\c(%rsp), %xmm9
	subsd \uo+8*\c(%rsp), %xmm9
	mulsd \so(%rsp), %xmm9
	addsd \fo+8*\c(%rsp), %xmm9
	movsd %xmm9, O_FO+8*\c(%rsp)
	.endm

	/* HLLC star-state flux for side K (kb = state base, uo/fo/eo = slots, so = S slot) */
	.macro HLLC_K kb, uo, fo, eo, so
	movsd \so(%rsp), %xmm0
	subsd O_QS(%rsp), %xmm0         /* d = S - qs */
	movsd %xmm0, O_DD(%rsp)

	movsd \so(%rsp), %xmm1
	subsd 8(\kb), %xmm1             /* S - u_K */
	movsd 0(\kb), %xmm2
	mulsd %xmm1, %xmm2              /* rho_K*(S-u_K) */
	divsd O_DD(%rsp), %xmm2
	movsd %xmm2, O_US+0(%rsp)       /* Us0 */

	movapd %xmm2, %xmm3
	mulsd O_QS(%rsp), %xmm3         /* Us0*qs */
	movsd %xmm3, O_US+8(%rsp)       /* Us1 */

	movsd 0(\kb), %xmm4
	mulsd 16(\kb), %xmm4            /* rho_K*v_K */
	mulsd %xmm1, %xmm4
	divsd O_DD(%rsp), %xmm4
	movsd %xmm4, O_US+16(%rsp)      /* Us2 */

	movsd 0(\kb), %xmm5
	mulsd 24(\kb), %xmm5            /* rho_K*w_K */
	mulsd %xmm1, %xmm5
	divsd O_DD(%rsp), %xmm5
	movsd %xmm5, O_US+24(%rsp)      /* Us3 */

	movsd \eo(%rsp), %xmm6
	mulsd %xmm1, %xmm6
	divsd O_DD(%rsp), %xmm6         /* E_K*(S-u_K)/d */
	movsd O_PS(%rsp), %xmm7
	mulsd O_QS(%rsp), %xmm7         /* ps*qs */
	movsd 32(\kb), %xmm8
	mulsd 8(\kb), %xmm8             /* p_K*u_K */
	subsd %xmm8, %xmm7
	divsd O_DD(%rsp), %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, O_US+32(%rsp)      /* Us4 */

	HFC \uo, \fo, \so, 0
	HFC \uo, \fo, \so, 1
	HFC \uo, \fo, \so, 2
	HFC \uo, \fo, \so, 3
	HFC \uo, \fo, \so, 4
	jmp .Lstore_FO
	.endm

	.section .rodata
	.align 8
.LHALF:
	.double 0.5

	.text
	.globl spark_riemann
	.type spark_riemann, @function
spark_riemann:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $FRAME, %rsp

	movsd %xmm0, O_TINY(%rsp)
	mov %rdi, %r12                  /* n */
	mov %rdx, %r13                  /* qp, cell f-1 at f=0 */
	lea 56(%rsi), %r14              /* qm + 56, cell f at f=0 */
	mov %rcx, %r15                  /* shock */
	mov %r9, %rbp                   /* flux */
	mov %r8, %r11                   /* hybrid */
	xorpd %xmm15, %xmm15            /* 0.0 */
	xor %ebx, %ebx                  /* f = 0 */

.Lloop:
	cmp %r12, %rbx
	jg .Ldone

	/* ---- zero-flux test: any of rhoL, rhoR, pL, pR in (0, tiny) ---- */
	movsd 0(%r13), %xmm0
	ucomisd %xmm15, %xmm0
	jbe .Lc1
	ucomisd O_TINY(%rsp), %xmm0
	jb .Lzero
.Lc1:
	movsd 0(%r14), %xmm0
	ucomisd %xmm15, %xmm0
	jbe .Lc2
	ucomisd O_TINY(%rsp), %xmm0
	jb .Lzero
.Lc2:
	movsd 32(%r13), %xmm0
	ucomisd %xmm15, %xmm0
	jbe .Lc3
	ucomisd O_TINY(%rsp), %xmm0
	jb .Lzero
.Lc3:
	movsd 32(%r14), %xmm0
	ucomisd %xmm15, %xmm0
	jbe .Lc4
	ucomisd O_TINY(%rsp), %xmm0
	jb .Lzero
.Lc4:

	/* ---- sound speeds ---- */
	movsd 40(%r13), %xmm0
	mulsd 32(%r13), %xmm0           /* gamma*p */
	divsd 0(%r13), %xmm0            /* /rho */
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, O_CL(%rsp)

	movsd 40(%r14), %xmm0
	mulsd 32(%r14), %xmm0
	divsd 0(%r14), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, O_CR(%rsp)

	/* ---- wave speeds ---- */
	movsd 8(%r13), %xmm0
	subsd O_CL(%rsp), %xmm0         /* uL - cL */
	movsd 8(%r14), %xmm1
	subsd O_CR(%rsp), %xmm1         /* uR - cR */
	minsd %xmm1, %xmm0
	movsd %xmm0, O_SL(%rsp)

	movsd 8(%r13), %xmm0
	addsd O_CL(%rsp), %xmm0         /* uL + cL */
	movsd 8(%r14), %xmm1
	addsd O_CR(%rsp), %xmm1         /* uR + cR */
	maxsd %xmm1, %xmm0
	movsd %xmm0, O_SR(%rsp)

	/* ---- states and fluxes of both sides ---- */
	FSTATE %r13, O_UL, O_FL, O_EL
	FSTATE %r14, O_UR, O_FR, O_ER

	/* ---- choose HLLE or HLLC ---- */
	test %r11, %r11
	jz .Lhllc
	mov 0(%r15), %rax               /* shock of cell f-1 */
	test %rax, %rax
	jnz .Lhlle
	mov 8(%r15), %rax               /* shock of cell f */
	test %rax, %rax
	jnz .Lhlle
	jmp .Lhllc

	/* ================= HLLE ================= */
.Lhlle:
	movsd O_SL(%rsp), %xmm0
	ucomisd %xmm15, %xmm0
	ja .Luse_FL                     /* SL > 0 */
	movsd O_SR(%rsp), %xmm1
	ucomisd %xmm15, %xmm1
	jb .Luse_FR                     /* SR < 0 */

	movsd O_SR(%rsp), %xmm0
	subsd O_SL(%rsp), %xmm0
	movsd %xmm0, O_DEN(%rsp)        /* SR - SL */
	movsd O_SR(%rsp), %xmm0
	mulsd O_SL(%rsp), %xmm0
	movsd %xmm0, O_SRSL(%rsp)       /* SR*SL */

	HLLE_C 0
	HLLE_C 1
	HLLE_C 2
	HLLE_C 3
	HLLE_C 4
	jmp .Lstore_FO

	/* ================= HLLC ================= */
.Lhllc:
	movsd O_SL(%rsp), %xmm0
	ucomisd %xmm15, %xmm0
	jae .Luse_FL                    /* SL >= 0 */

	/* numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
	movsd 0(%r14), %xmm0
	mulsd 8(%r14), %xmm0            /* rhoR*uR */
	movsd O_SR(%rsp), %xmm1
	subsd 8(%r14), %xmm1            /* SR-uR */
	mulsd %xmm1, %xmm0              /* A */
	movsd 0(%r13), %xmm2
	mulsd 8(%r13), %xmm2            /* rhoL*uL */
	movsd O_SL(%rsp), %xmm3
	subsd 8(%r13), %xmm3            /* SL-uL */
	mulsd %xmm3, %xmm2              /* B */
	subsd %xmm2, %xmm0              /* A-B */
	addsd 32(%r13), %xmm0           /* + pL */
	subsd 32(%r14), %xmm0           /* - pR  => numerator */

	/* denominator: rhoR*(SR-uR) - rhoL*(SL-uL) */
	movsd 0(%r14), %xmm4
	mulsd %xmm1, %xmm4
	movsd 0(%r13), %xmm5
	mulsd %xmm3, %xmm5
	subsd %xmm5, %xmm4
	divsd %xmm4, %xmm0              /* qs */
	movsd %xmm0, O_QS(%rsp)

	/* ps = rhoL*(SL-uL)*(qs-uL) + pL */
	movsd 0(%r13), %xmm0
	mulsd %xmm3, %xmm0              /* rhoL*(SL-uL) */
	movsd O_QS(%rsp), %xmm1
	subsd 8(%r13), %xmm1            /* qs-uL */
	mulsd %xmm1, %xmm0
	addsd 32(%r13), %xmm0
	movsd %xmm0, O_PS(%rsp)

	/* if qs >= 0: K = L, S = SL */
	movsd O_QS(%rsp), %xmm0
	ucomisd %xmm15, %xmm0
	jb .Lqs_neg
	HLLC_K %r13, O_UL, O_FL, O_EL, O_SL

.Lqs_neg:
	/* else if SR >= 0: K = R, S = SR */
	movsd O_SR(%rsp), %xmm0
	ucomisd %xmm15, %xmm0
	jb .Lsr_neg
	HLLC_K %r14, O_UR, O_FR, O_ER, O_SR

.Lsr_neg:
	/* else F = F_R */
	jmp .Luse_FR

	/* ================= stores ================= */
.Luse_FL:
	STOREF O_FL
	jmp .Lnext

.Luse_FR:
	STOREF O_FR
	jmp .Lnext

.Lstore_FO:
	STOREF O_FO
	jmp .Lnext

.Lzero:
	movq $0, 0(%rbp)
	movq $0, 8(%rbp)
	movq $0, 16(%rbp)
	movq $0, 24(%rbp)
	movq $0, 32(%rbp)
	/* fall through */

.Lnext:
	add $56, %r13
	add $56, %r14
	add $8, %r15
	add $40, %rbp
	inc %rbx
	jmp .Lloop

.Ldone:
	add $FRAME, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size spark_riemann, .-spark_riemann

	.section .note.GNU-stack,"",@progbits
