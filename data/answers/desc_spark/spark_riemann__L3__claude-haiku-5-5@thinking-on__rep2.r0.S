/* spark_riemann: HLLC/HLLE Riemann fluxes for n+1 faces (SysV x86-64, AT&T syntax).
 * Scalar SSE2 only; no calls. Callee-saved registers are preserved. */

	.text
	.globl spark_riemann
	.type spark_riemann, @function

/* Stack frame layout (byte offsets from rsp) */
	.equ L_RHO, 0
	.equ L_U,   8
	.equ L_V,   16
	.equ L_W,   24
	.equ L_P,   32
	.equ L_G,   40
	.equ L_E,   48
	.equ R_RHO, 56
	.equ R_U,   64
	.equ R_V,   72
	.equ R_W,   80
	.equ R_P,   88
	.equ R_G,   96
	.equ R_E,   104
	.equ CL,    112
	.equ CR,    120
	.equ ETL,   128
	.equ ETR,   136
	.equ SL,    144
	.equ SR,    152
	.equ QS,    160
	.equ PS,    168
	.equ FL0,   176	/* physical flux left,  5 slots */
	.equ FR0,   216	/* physical flux right, 5 slots */
	.equ UL0,   256	/* conserved left,      5 slots */
	.equ UR0,   296	/* conserved right,     5 slots */
	.equ TINY,  336
	.equ HYB,   344
	.equ MODE,  352
	.equ STAR0, 360	/* star state, 5 slots */
	.equ FRAME, 408

/* PREP: sound speed, total energy, conserved vector, physical flux of one side */
	.macro PREP rh, uu, vv, ww, pp, gg, ee, cc, tt, cs, ph
	movsd \gg(%rsp), %xmm0
	mulsd \pp(%rsp), %xmm0
	divsd \rh(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, \cc(%rsp)

	movsd \uu(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd \vv(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd \ww(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd \rh(%rsp), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd \ee(%rsp), %xmm0
	movsd %xmm0, \tt(%rsp)

	movsd \rh(%rsp), %xmm1		/* rho */
	movsd \uu(%rsp), %xmm2
	mulsd %xmm1, %xmm2		/* rho*u */
	movsd \vv(%rsp), %xmm3
	mulsd %xmm1, %xmm3		/* rho*v */
	movsd \ww(%rsp), %xmm4
	mulsd %xmm1, %xmm4		/* rho*w */
	movsd %xmm1, \cs(%rsp)
	movsd %xmm2, \cs+8(%rsp)
	movsd %xmm3, \cs+16(%rsp)
	movsd %xmm4, \cs+24(%rsp)
	movsd \tt(%rsp), %xmm5
	movsd %xmm5, \cs+32(%rsp)

	movsd %xmm2, \ph(%rsp)		/* rho*u */
	movsd %xmm2, %xmm6
	mulsd \uu(%rsp), %xmm6
	addsd \pp(%rsp), %xmm6
	movsd %xmm6, \ph+8(%rsp)	/* rho*u*u + p */
	movsd %xmm2, %xmm6
	mulsd \vv(%rsp), %xmm6
	movsd %xmm6, \ph+16(%rsp)	/* rho*u*v */
	movsd %xmm2, %xmm6
	mulsd \ww(%rsp), %xmm6
	movsd %xmm6, \ph+24(%rsp)	/* rho*u*w */
	movsd \tt(%rsp), %xmm6
	addsd \pp(%rsp), %xmm6
	mulsd \uu(%rsp), %xmm6
	movsd %xmm6, \ph+32(%rsp)	/* (E+p)*u */
	.endm

/* CHK: if 0 < x < tiny (x = slot s), jump to .Lzero. xmm1 = 0, xmm7 = tiny */
	.macro CHK s, skip
	movsd \s(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jbe \skip
	ucomisd %xmm0, %xmm7
	ja .Lzero
\skip:
	.endm

/* STARFLUX: HLLC star-state flux on one side.
 * S = wave speed, UU/PP = side u and p slots, CN = side conserved base,
 * PH = side physical flux base. Writes 5 values to (%r9). */
	.macro STARFLUX S, UU, PP, CN, PH
	movsd \S(%rsp), %xmm6
	subsd QS(%rsp), %xmm6		/* d = S - qs */
	movsd \S(%rsp), %xmm7
	subsd \UU(%rsp), %xmm7		/* S - u */
	divsd %xmm6, %xmm7		/* r = (S-u)/(S-qs) */

	movsd \CN(%rsp), %xmm0
	mulsd %xmm7, %xmm0		/* star0 = rho*r */
	movsd %xmm0, %xmm1
	mulsd QS(%rsp), %xmm1		/* star1 = rho*r*qs */
	movsd \CN+16(%rsp), %xmm2
	mulsd %xmm7, %xmm2		/* star2 = rho*v*r */
	movsd \CN+24(%rsp), %xmm3
	mulsd %xmm7, %xmm3		/* star3 = rho*w*r */
	movsd \CN+32(%rsp), %xmm4
	mulsd %xmm7, %xmm4		/* E*r */
	movsd PS(%rsp), %xmm5
	mulsd QS(%rsp), %xmm5		/* ps*qs */
	movsd \PP(%rsp), %xmm8
	mulsd \UU(%rsp), %xmm8		/* p*u */
	subsd %xmm8, %xmm5
	divsd %xmm6, %xmm5		/* (ps*qs - p*u)/(S-qs) */
	addsd %xmm5, %xmm4		/* star4 */

	movsd %xmm0, STAR0(%rsp)
	movsd %xmm1, STAR0+8(%rsp)
	movsd %xmm2, STAR0+16(%rsp)
	movsd %xmm3, STAR0+24(%rsp)
	movsd %xmm4, STAR0+32(%rsp)

	xor %ecx, %ecx
.Lst\@:
	movsd STAR0(%rsp,%rcx,8), %xmm0
	subsd \CN(%rsp,%rcx,8), %xmm0	/* star - U_side */
	mulsd \S(%rsp), %xmm0		/* S*(...) */
	addsd \PH(%rsp,%rcx,8), %xmm0	/* + F_side */
	movsd %xmm0, (%r9,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jb .Lst\@
	.endm

/* ---------------------------------------------------------------- */
spark_riemann:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $FRAME, %rsp

	mov %rdi, %r13			/* n */
	mov %rdx, %r14			/* qp */
	mov %rsi, %r15			/* qm */
	mov %rcx, %rbx			/* shock */
	mov %r9, %rbp			/* flux */
	mov %r8, HYB(%rsp)		/* hybrid */
	movsd %xmm0, TINY(%rsp)		/* tiny */

	xor %r12d, %r12d		/* f = 0 */

.Lloop:
	cmp %r13, %r12
	jg .Ldone

	/* r9 = flux + 40*f */
	mov %r12, %r9
	imul $40, %r9, %r9
	add %rbp, %r9

	/* rsi = qp + 56*f (left state), rdi = qm + 56*(f+1) (right state) */
	mov %r12, %rax
	imul $56, %rax, %rax
	lea (%r14,%rax), %rsi
	lea 56(%r15,%rax), %rdi

	xor %ecx, %ecx
.Lld1:
	movsd (%rsi,%rcx,8), %xmm0
	movsd %xmm0, (%rsp,%rcx,8)
	inc %rcx
	cmp $7, %rcx
	jb .Lld1

	xor %ecx, %ecx
.Lld2:
	movsd (%rdi,%rcx,8), %xmm0
	movsd %xmm0, 56(%rsp,%rcx,8)
	inc %rcx
	cmp $7, %rcx
	jb .Lld2

	/* HLLE mode = hybrid != 0 && (shock[f] || shock[f+1]) */
	mov (%rbx,%r12,8), %rax
	or 8(%rbx,%r12,8), %rax
	xor %edx, %edx
	test %rax, %rax
	jz .Lm1
	cmpq $0, HYB(%rsp)
	je .Lm1
	mov $1, %edx
.Lm1:
	mov %rdx, MODE(%rsp)

	/* zero flux if any density/pressure lies in (0, tiny) */
	movsd TINY(%rsp), %xmm7
	xorpd %xmm1, %xmm1
	CHK L_RHO, .Lc1
	CHK R_RHO, .Lc2
	CHK L_P, .Lc3
	CHK R_P, .Lc4

	/* state quantities */
	PREP L_RHO, L_U, L_V, L_W, L_P, L_G, L_E, CL, ETL, UL0, FL0
	PREP R_RHO, R_U, R_V, R_W, R_P, R_G, R_E, CR, ETR, UR0, FR0

	/* Davis wave speeds */
	movsd L_U(%rsp), %xmm0
	subsd CL(%rsp), %xmm0
	movsd R_U(%rsp), %xmm1
	subsd CR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SL(%rsp)

	movsd L_U(%rsp), %xmm0
	addsd CL(%rsp), %xmm0
	movsd R_U(%rsp), %xmm1
	addsd CR(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SR(%rsp)

	cmpq $0, MODE(%rsp)
	jne .Lhlle

/* ---------------- HLLC ---------------- */
	xorpd %xmm1, %xmm1
	movsd SL(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcopyl			/* SL >= 0 */

	/* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR) / (rhoR (SR-uR) - rhoL (SL-uL)) */
	movsd SR(%rsp), %xmm0
	subsd R_U(%rsp), %xmm0		/* A = SR - uR */
	movsd R_RHO(%rsp), %xmm1
	mulsd R_U(%rsp), %xmm1
	mulsd %xmm0, %xmm1		/* rhoR*uR*A */
	movsd SL(%rsp), %xmm2
	subsd L_U(%rsp), %xmm2		/* B = SL - uL */
	movsd L_RHO(%rsp), %xmm3
	mulsd L_U(%rsp), %xmm3
	mulsd %xmm2, %xmm3		/* rhoL*uL*B */
	subsd %xmm3, %xmm1
	addsd L_P(%rsp), %xmm1
	subsd R_P(%rsp), %xmm1		/* numerator */
	movsd R_RHO(%rsp), %xmm4
	mulsd %xmm0, %xmm4		/* rhoR*A */
	movsd L_RHO(%rsp), %xmm5
	mulsd %xmm2, %xmm5		/* rhoL*B */
	subsd %xmm5, %xmm4		/* denominator */
	divsd %xmm4, %xmm1		/* qs */
	movsd %xmm1, QS(%rsp)

	/* ps = rhoL*B*(qs-uL) + pL */
	movsd QS(%rsp), %xmm6
	subsd L_U(%rsp), %xmm6
	mulsd %xmm6, %xmm5
	addsd L_P(%rsp), %xmm5
	movsd %xmm5, PS(%rsp)

	movsd QS(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jae .Lhl_left			/* qs >= 0 */

	movsd SR(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lhl_right			/* qs < 0 and SR >= 0 */
	jmp .Lcopyr			/* SR < 0 */

.Lhl_left:
	STARFLUX SL, L_U, L_P, UL0, FL0
	jmp .Lnext

.Lhl_right:
	STARFLUX SR, R_U, R_P, UR0, FR0
	jmp .Lnext

/* ---------------- HLLE ---------------- */
.Lhlle:
	xorpd %xmm1, %xmm1
	movsd SL(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	ja .Lcopyl			/* SL > 0 */
	movsd SR(%rsp), %xmm0
	ucomisd %xmm0, %xmm1
	ja .Lcopyr			/* SR < 0 */

	xor %ecx, %ecx
.Lhg:
	movsd SR(%rsp), %xmm2
	mulsd FL0(%rsp,%rcx,8), %xmm2	/* SR*FL */
	movsd SL(%rsp), %xmm3
	mulsd FR0(%rsp,%rcx,8), %xmm3	/* SL*FR */
	subsd %xmm3, %xmm2
	movsd UR0(%rsp,%rcx,8), %xmm4
	subsd UL0(%rsp,%rcx,8), %xmm4	/* UR - UL */
	movsd SR(%rsp), %xmm5
	mulsd SL(%rsp), %xmm5
	mulsd %xmm4, %xmm5		/* SR*SL*(UR-UL) */
	addsd %xmm5, %xmm2
	movsd SR(%rsp), %xmm6
	subsd SL(%rsp), %xmm6		/* SR - SL */
	divsd %xmm6, %xmm2
	movsd %xmm2, (%r9,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jb .Lhg
	jmp .Lnext

/* ---------------- copy paths ---------------- */
.Lcopyl:
	xor %ecx, %ecx
.Lcl:
	movsd FL0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, (%r9,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jb .Lcl
	jmp .Lnext

.Lcopyr:
	xor %ecx, %ecx
.Lcr:
	movsd FR0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, (%r9,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jb .Lcr
	jmp .Lnext

/* ---------------- zero flux ---------------- */
.Lzero:
	xorpd %xmm0, %xmm0
	xor %ecx, %ecx
.Lzl:
	movsd %xmm0, (%r9,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jb .Lzl
	jmp .Lnext

/* ---------------- next face ---------------- */
.Lnext:
	inc %r12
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

	.section .rodata
	.align 8
HALF:
	.double 0.5

	.section .note.GNU-stack,"",@progbits
