	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

// void spark_riemann(long n, const double *qm, const double *qp,
//                    const long *shock, long hybrid, double tiny,
//                    double *flux)
//
// rdi = n
// rsi = qm
// rdx = qp
// rcx = shock
// r8  = hybrid
// xmm0 = tiny
// r9  = flux
//
// enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 };

spark_riemann:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$256, %rsp

	// Local layout on stack (relative to %rsp):
	//   0  .. 39   UL[5]
	//   40 .. 79   UR[5]
	//   80 .. 119  FL[5]
	//   120..159   FR[5]
	//   160..199   US[5]
	//   200        tiny
	//   208        SL
	//   216        SR

	vmovsd	%xmm0, 200(%rsp)		// tiny

	// r10 = face counter f, r11 = n (loop bound)
	xor	%r10, %r10
	mov	%rdi, %r11

	// Base pointers:
	//  L = qp + 7*f     -> advances by 56 each iteration
	//  R = qm + 7*(f+1) -> advances by 56 each iteration
	add	$56, %rsi			// rsi = qm + 7*1  (R for f=0)

	// r12 = L pointer, r13 = R pointer, r14 = flux ptr, r15 = shock ptr
	mov	%rdx, %r12
	mov	%rsi, %r13
	mov	%r9,  %r14
	mov	%rcx, %r15

	mov	%r8, %rbx			// hybrid

.Lloop:
	// ---- load primitive states ----
	vmovsd	0(%r12), %xmm1			// rL
	vmovsd	8(%r12), %xmm2			// uL
	vmovsd	32(%r12), %xmm3			// pL
	vmovsd	0(%r13), %xmm4			// rR
	vmovsd	8(%r13), %xmm5			// uR
	vmovsd	32(%r13), %xmm6			// pR

	// ---- tiny / positivity check ----
	vmovsd	200(%rsp), %xmm0		// tiny
	vxorpd	%xmm7, %xmm7, %xmm7		// 0.0

	// (rL < tiny && rL > 0)
	vcmpltsd %xmm0, %xmm1, %xmm8
	vcmpltsd %xmm1, %xmm7, %xmm9
	vandpd	%xmm9, %xmm8, %xmm8
	// (rR < tiny && rR > 0)
	vcmpltsd %xmm0, %xmm4, %xmm9
	vcmpltsd %xmm4, %xmm7, %xmm10
	vandpd	%xmm10, %xmm9, %xmm9
	vorpd	%xmm9, %xmm8, %xmm8
	// (pL < tiny && pL > 0)
	vcmpltsd %xmm0, %xmm3, %xmm9
	vcmpltsd %xmm3, %xmm7, %xmm10
	vandpd	%xmm10, %xmm9, %xmm9
	vorpd	%xmm9, %xmm8, %xmm8
	// (pR < tiny && pR > 0)
	vcmpltsd %xmm0, %xmm6, %xmm9
	vcmpltsd %xmm6, %xmm7, %xmm10
	vandpd	%xmm10, %xmm9, %xmm9
	vorpd	%xmm9, %xmm8, %xmm8

	vmovmskpd %xmm8, %eax
	test	$1, %eax
	jz	.Lno_tiny

	// zero out 5 flux components and continue
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%xmm0, 0(%r14)
	vmovupd	%xmm0, 16(%r14)
	vmovsd	%xmm0, 32(%r14)
	jmp	.Lnext

.Lno_tiny:
	// ---- sound speeds ----
	// cL = sqrt(L[GAMC]*pL/rL)
	vmovsd	40(%r12), %xmm8			// gamcL
	vmulsd	%xmm3, %xmm8, %xmm8
	vdivsd	%xmm1, %xmm8, %xmm8
	vsqrtsd	%xmm8, %xmm8, %xmm8		// cL
	// cR = sqrt(R[GAMC]*pR/rR)
	vmovsd	40(%r13), %xmm9
	vmulsd	%xmm6, %xmm9, %xmm9
	vdivsd	%xmm4, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9		// cR

	// SL = (uL-cL) < (uR-cR) ? (uL-cL) : (uR-cR)
	vsubsd	%xmm8, %xmm2, %xmm10		// uL-cL
	vsubsd	%xmm9, %xmm5, %xmm11		// uR-cR
	vcmpltsd %xmm11, %xmm10, %xmm12
	vblendvpd %xmm12, %xmm10, %xmm11, %xmm13	// SL
	// SR = (uL+cL) > (uR+cR) ? (uL+cL) : (uR+cR)
	vaddsd	%xmm8, %xmm2, %xmm10		// uL+cL
	vaddsd	%xmm9, %xmm5, %xmm11		// uR+cR
	vcmpltsd %xmm10, %xmm11, %xmm12		// (uR+cR) < (uL+cL)
	vblendvpd %xmm12, %xmm10, %xmm11, %xmm14	// SR

	vmovsd	%xmm13, 208(%rsp)		// SL
	vmovsd	%xmm14, 216(%rsp)		// SR

	// ---- conserved states and physical fluxes ----
	// Left
	vmovsd	16(%r12), %xmm8			// vyL
	vmovsd	24(%r12), %xmm9			// vzL
	vmulsd	%xmm2, %xmm2, %xmm10		// uL*uL
	vmulsd	%xmm8, %xmm8, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm9, %xmm9, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10		// u2L

	vmovsd	%xmm1, 0(%rsp)			// UL[0] = rL
	vmulsd	%xmm2, %xmm1, %xmm11
	vmovsd	%xmm11, 8(%rsp)			// UL[1] = rL*uL
	vmulsd	%xmm8, %xmm1, %xmm12
	vmovsd	%xmm12, 16(%rsp)		// UL[2]
	vmulsd	%xmm9, %xmm1, %xmm12
	vmovsd	%xmm12, 24(%rsp)		// UL[3]
	vmulsd	%xmm10, %xmm1, %xmm12		// rL*u2L
	vmovsd	.LC_half(%rip), %xmm15
	vmulsd	%xmm15, %xmm12, %xmm12
	vaddsd	48(%r12), %xmm12, %xmm12	// + rhoeL
	vmovsd	%xmm12, 32(%rsp)		// UL[4]

	// FL
	vmulsd	%xmm2, %xmm1, %xmm11		// FL[0] = rL*uL
	vmovsd	%xmm11, 80(%rsp)
	vmulsd	%xmm2, %xmm11, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, 88(%rsp)			// FL[1]
	vmulsd	%xmm8, %xmm11, %xmm0
	vmovsd	%xmm0, 96(%rsp)			// FL[2]
	vmulsd	%xmm9, %xmm11, %xmm0
	vmovsd	%xmm0, 104(%rsp)		// FL[3]
	vaddsd	%xmm3, %xmm12, %xmm0		// UL[4]+pL
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 112(%rsp)		// FL[4]

	// Right
	vmovsd	16(%r13), %xmm8			// vyR
	vmovsd	24(%r13), %xmm9			// vzR
	vmulsd	%xmm5, %xmm5, %xmm10
	vmulsd	%xmm8, %xmm8, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm9, %xmm9, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10		// u2R

	vmovsd	%xmm4, 40(%rsp)			// UR[0] = rR
	vmulsd	%xmm5, %xmm4, %xmm11
	vmovsd	%xmm11, 48(%rsp)		// UR[1]
	vmulsd	%xmm8, %xmm4, %xmm12
	vmovsd	%xmm12, 56(%rsp)		// UR[2]
	vmulsd	%xmm9, %xmm4, %xmm12
	vmovsd	%xmm12, 64(%rsp)		// UR[3]
	vmulsd	%xmm10, %xmm4, %xmm12
	vmulsd	%xmm15, %xmm12, %xmm12
	vaddsd	48(%r13), %xmm12, %xmm12
	vmovsd	%xmm12, 72(%rsp)		// UR[4]

	// FR
	vmulsd	%xmm5, %xmm4, %xmm11		// FR[0] = rR*uR
	vmovsd	%xmm11, 120(%rsp)
	vmulsd	%xmm5, %xmm11, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0
	vmovsd	%xmm0, 128(%rsp)		// FR[1]
	vmulsd	%xmm8, %xmm11, %xmm0
	vmovsd	%xmm0, 136(%rsp)		// FR[2]
	vmulsd	%xmm9, %xmm11, %xmm0
	vmovsd	%xmm0, 144(%rsp)		// FR[3]
	vaddsd	%xmm6, %xmm12, %xmm0		// UR[4]+pR
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, 152(%rsp)		// FR[4]

	// ---- hybrid / HLL branch ----
	test	%rbx, %rbx
	jz	.Lhllc
	mov	0(%r15), %rax			// shock[f]
	or	8(%r15), %rax			// shock[f+1]
	test	%rax, %rax
	jz	.Lhllc

	// HLL path
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	208(%rsp), %xmm13		// SL
	vmovsd	216(%rsp), %xmm14		// SR
	vcmpltsd %xmm13, %xmm0, %xmm1		// 0 < SL
	vmovmskpd %xmm1, %eax
	test	$1, %eax
	jnz	.Lcopy_FL
	vcmpltsd %xmm0, %xmm14, %xmm1		// SR < 0
	vmovmskpd %xmm1, %eax
	test	$1, %eax
	jnz	.Lcopy_FR

	// F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
	vsubsd	%xmm13, %xmm14, %xmm2		// SR-SL
	vmulsd	%xmm13, %xmm14, %xmm3		// SR*SL
	vbroadcastsd %xmm13, %ymm13
	vbroadcastsd %xmm14, %ymm14
	vbroadcastsd %xmm3,  %ymm3
	vbroadcastsd %xmm2,  %ymm2

	// first four components vectorized
	vmovupd	80(%rsp), %ymm4			// FL[0..3]
	vmovupd	120(%rsp), %ymm5		// FR[0..3]
	vmovupd	40(%rsp), %ymm6			// UR[0..3]
	vmovupd	0(%rsp), %ymm7			// UL[0..3]
	vmulpd	%ymm14, %ymm4, %ymm4		// SR*FL
	vmulpd	%ymm13, %ymm5, %ymm5		// SL*FR
	vsubpd	%ymm5, %ymm4, %ymm4
	vsubpd	%ymm7, %ymm6, %ymm6		// UR-UL
	vmulpd	%ymm3, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vdivpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, 0(%r14)

	// fifth component scalar
	vmovsd	112(%rsp), %xmm4		// FL[4]
	vmovsd	152(%rsp), %xmm5		// FR[4]
	vmulsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm13, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmovsd	72(%rsp), %xmm6			// UR[4]
	vsubsd	32(%rsp), %xmm6, %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, 32(%r14)
	vzeroupper
	jmp	.Lnext

.Lcopy_FL:
	vmovupd	80(%rsp), %ymm0
	vmovupd	%ymm0, 0(%r14)
	vmovsd	112(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r14)
	vzeroupper
	jmp	.Lnext

.Lcopy_FR:
	vmovupd	120(%rsp), %ymm0
	vmovupd	%ymm0, 0(%r14)
	vmovsd	152(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r14)
	vzeroupper
	jmp	.Lnext

.Lhllc:
	// SL >= 0.0 selects FL
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	208(%rsp), %xmm13		// SL
	vmovsd	216(%rsp), %xmm14		// SR
	vcmplesd %xmm13, %xmm0, %xmm1		// 0 <= SL
	vmovmskpd %xmm1, %eax
	test	$1, %eax
	jnz	.Lcopy_FL

	// qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
	//    / (rR*(SR-uR) - rL*(SL-uL))
	// xmm1=rL xmm2=uL xmm3=pL xmm4=rR xmm5=uR xmm6=pR still live
	vsubsd	%xmm5, %xmm14, %xmm7		// nR = SR-uR
	vsubsd	%xmm2, %xmm13, %xmm8		// nL = SL-uL
	vmulsd	%xmm4, %xmm7, %xmm9		// rR*nR
	vmulsd	%xmm1, %xmm8, %xmm10		// rL*nL
	vsubsd	%xmm10, %xmm9, %xmm11		// denom
	vmulsd	%xmm5, %xmm9, %xmm9		// rR*uR*nR
	vmulsd	%xmm2, %xmm10, %xmm10		// rL*uL*nL
	vsubsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm3, %xmm9, %xmm9
	vsubsd	%xmm6, %xmm9, %xmm9		// numer
	vdivsd	%xmm11, %xmm9, %xmm9		// qs

	// ps = rL*nL*(qs-uL) + pL
	vsubsd	%xmm2, %xmm9, %xmm10		// qs-uL
	vmulsd	%xmm8, %xmm1, %xmm11		// rL*nL
	vmulsd	%xmm10, %xmm11, %xmm11
	vaddsd	%xmm3, %xmm11, %xmm11		// ps

	// dL = SL-qs, dR = SR-qs
	vsubsd	%xmm9, %xmm13, %xmm12		// dL
	vsubsd	%xmm9, %xmm14, %xmm15		// dR

	// qs >= 0.0 selects left star state
	vxorpd	%xmm0, %xmm0, %xmm0
	vcmplesd %xmm9, %xmm0, %xmm10		// 0 <= qs
	vmovmskpd %xmm10, %eax
	test	$1, %eax
	jnz	.Lstar_left

	// SR >= 0.0 selects right star state
	vcmplesd %xmm14, %xmm0, %xmm10
	vmovmskpd %xmm10, %eax
	test	$1, %eax
	jnz	.Lstar_right
	jmp	.Lcopy_FR

.Lstar_left:
	// S = SL; U = UL; FF = FL
	// ratio = nL/dL
	vdivsd	%xmm12, %xmm8, %xmm10		// nL/dL
	vmovsd	0(%rsp), %xmm0			// UL[0]
	vmulsd	%xmm10, %xmm0, %xmm0		// US[0]
	vmovsd	%xmm0, 160(%rsp)
	vmulsd	%xmm9, %xmm0, %xmm1		// US[1] = US[0]*qs
	vmovsd	%xmm1, 168(%rsp)
	vmovsd	16(%rsp), %xmm1			// UL[2]
	vmulsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, 176(%rsp)
	vmovsd	24(%rsp), %xmm1			// UL[3]
	vmulsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, 184(%rsp)
	vmovsd	32(%rsp), %xmm1			// UL[4]
	vmulsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm9, %xmm11, %xmm2		// ps*qs
	vmovsd	8(%r12), %xmm3
	vmulsd	32(%r12), %xmm3, %xmm3		// pL*uL
	vsubsd	%xmm3, %xmm2, %xmm2
	vdivsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, 192(%rsp)		// US[4]

	// F[v] = FL[v] + SL*(US[v]-UL[v])
	vbroadcastsd %xmm13, %ymm5		// SL
	vmovupd	160(%rsp), %ymm0		// US[0..3]
	vsubpd	0(%rsp), %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vaddpd	80(%rsp), %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r14)
	vmovsd	192(%rsp), %xmm0
	vsubsd	32(%rsp), %xmm0, %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	112(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r14)
	vzeroupper
	jmp	.Lnext

.Lstar_right:
	// S = SR; U = UR; FF = FR
	vdivsd	%xmm15, %xmm7, %xmm10		// nR/dR
	vmovsd	40(%rsp), %xmm0			// UR[0]
	vmulsd	%xmm10, %xmm0, %xmm0
	vmovsd	%xmm0, 160(%rsp)
	vmulsd	%xmm9, %xmm0, %xmm1
	vmovsd	%xmm1, 168(%rsp)
	vmovsd	56(%rsp), %xmm1			// UR[2]
	vmulsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, 176(%rsp)
	vmovsd	64(%rsp), %xmm1			// UR[3]
	vmulsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, 184(%rsp)
	vmovsd	72(%rsp), %xmm1			// UR[4]
	vmulsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm9, %xmm11, %xmm2		// ps*qs
	vmovsd	8(%r13), %xmm3
	vmulsd	32(%r13), %xmm3, %xmm3		// pR*uR
	vsubsd	%xmm3, %xmm2, %xmm2
	vdivsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, 192(%rsp)		// US[4]

	vbroadcastsd %xmm14, %ymm5		// SR
	vmovupd	160(%rsp), %ymm0
	vsubpd	40(%rsp), %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vaddpd	120(%rsp), %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r14)
	vmovsd	192(%rsp), %xmm0
	vsubsd	72(%rsp), %xmm0, %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	152(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r14)
	vzeroupper
	jmp	.Lnext

.Lnext:
	add	$56, %r12			// L += 7 doubles
	add	$56, %r13			// R += 7 doubles
	add	$40, %r14			// flux += 5 doubles
	add	$8,  %r15			// shock += 1
	inc	%r10
	cmp	%r11, %r10
	jle	.Lloop

	add	$256, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.align	8
.LC_half:
	.quad	0x3fe0000000000000		// 0.5

	.section	.note.GNU-stack,"",@progbits
