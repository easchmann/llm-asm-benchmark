	.globl spark_riemann
	.text

// Function: spark_riemann
// Parameters (System V):
//   rdi = n
//   rsi = qm
//   rdx = qp
//   rcx = shock
//   r8  = hybrid
//   xmm0 = tiny
//   r9  = flux

spark_riemann:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$512, %rsp

	// Save parameters
	mov	%rdi, %r10		// n
	mov	%rsi, %r11		// qm
	mov	%rdx, %rbx		// qp
	mov	%rcx, %r12		// shock
	mov	%r8, %r13		// hybrid
	movsd	%xmm0, %xmm15		// tiny
	mov	%r9, %r14		// flux

	// Constants
	xorpd	%xmm14, %xmm14		// 0.0
	mov	$0x3fe0000000000000, %rax
	movq	%rax, %xmm13		// 0.5

	// Index for flux: f from 0 to n
	xor	%r15, %r15		// f = 0
L_loop_f:
	cmp	%r10, %r15
	jg	L_done

	// L = qp + 7*f
	mov	%r15, %rax
	imul	$56, %rax		// 7*8=56
	add	%rbx, %rax
	mov	%rax, %r8		// L pointer

	// R = qm + 7*(f+1)
	lea	1(%r15), %rax
	imul	$56, %rax
	add	%r11, %rax
	mov	%rax, %r9		// R pointer

	// F = flux + 5*f
	mov	%r15, %rax
	imul	$40, %rax
	add	%r14, %rax
	mov	%rax, %r10		// F pointer

	// Load scalars from L
	movsd	0(%r8), %xmm0		// rL = L[0]
	movsd	8(%r8), %xmm1		// uL = L[1]
	movsd	16(%r8), %xmm2		// vL = L[2]
	movsd	24(%r8), %xmm3		// wL = L[3]
	movsd	32(%r8), %xmm4		// pL = L[4]
	movsd	40(%r8), %xmm5		// gammaL
	movsd	48(%r8), %xmm6		// eL

	// Load scalars from R
	movsd	0(%r9), %xmm7		// rR = R[0]
	movsd	8(%r9), %xmm8		// uR = R[1]
	movsd	16(%r9), %xmm9		// vR = R[2]
	movsd	24(%r9), %xmm10		// wR = R[3]
	movsd	32(%r9), %xmm11		// pR = R[4]
	movsd	40(%r9), %xmm12		// gammaR
	movsd	48(%r9), %xmm13		// eR

	// Check tiny condition
	// (rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
	// (pL < tiny && pL > 0) || (pR < tiny && pR > 0)
	comisd	%xmm15, %xmm0		// rL vs tiny
	jae	L_rL_ok
	xorpd	%xmm14, %xmm14
	comisd	%xmm14, %xmm0		// rL > 0
	jbe	L_rL_ok
	// Zero flux
	xorpd	%xmm0, %xmm0
	mov	$5, %ecx
	mov	%r10, %rdi
L_zero_loop1:
	movsd	%xmm0, (%rdi)
	add	$8, %rdi
	dec	%ecx
	jnz	L_zero_loop1
	jmp	L_next_f

L_rL_ok:
	comisd	%xmm15, %xmm7		// rR vs tiny
	jae	L_rR_ok
	xorpd	%xmm14, %xmm14
	comisd	%xmm14, %xmm7		// rR > 0
	jbe	L_rR_ok
	xorpd	%xmm0, %xmm0
	mov	$5, %ecx
	mov	%r10, %rdi
L_zero_loop2:
	movsd	%xmm0, (%rdi)
	add	$8, %rdi
	dec	%ecx
	jnz	L_zero_loop2
	jmp	L_next_f

L_rR_ok:
	comisd	%xmm15, %xmm4		// pL vs tiny
	jae	L_pL_ok
	xorpd	%xmm14, %xmm14
	comisd	%xmm14, %xmm4		// pL > 0
	jbe	L_pL_ok
	xorpd	%xmm0, %xmm0
	mov	$5, %ecx
	mov	%r10, %rdi
L_zero_loop3:
	movsd	%xmm0, (%rdi)
	add	$8, %rdi
	dec	%ecx
	jnz	L_zero_loop3
	jmp	L_next_f

L_pL_ok:
	comisd	%xmm15, %xmm11		// pR vs tiny
	jae	L_pR_ok
	xorpd	%xmm14, %xmm14
	comisd	%xmm14, %xmm11		// pR > 0
	jbe	L_pR_ok
	xorpd	%xmm0, %xmm0
	mov	$5, %ecx
	mov	%r10, %rdi
L_zero_loop4:
	movsd	%xmm0, (%rdi)
	add	$8, %rdi
	dec	%ecx
	jnz	L_zero_loop4
	jmp	L_next_f

L_pR_ok:
	// Compute cL = sqrt(gammaL * pL / rL)
	movapd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14		// gammaL * pL
	divsd	%xmm0, %xmm14		// / rL
	sqrtsd	%xmm14, %xmm14		// cL

	// Compute cR = sqrt(gammaR * pR / rR)
	movapd	%xmm12, %xmm13
	mulsd	%xmm11, %xmm13		// gammaR * pR
	divsd	%xmm7, %xmm13		// / rR
	sqrtsd	%xmm13, %xmm13		// cR

	// SL = min(uL - cL, uR - cR)
	movapd	%xmm1, %xmm0
	subsd	%xmm14, %xmm0		// uL - cL
	movapd	%xmm8, %xmm1
	subsd	%xmm13, %xmm1		// uR - cR
	minsd	%xmm0, %xmm1	
	movsd	%xmm1, 0(%rsp)		// SL

	// SR = max(uL + cL, uR + cR)
	movapd	%xmm1, %xmm0
	movapd	8(%r8), %xmm1
	addsd	%xmm14, %xmm1		// uL + cL
	movapd	8(%r9), %xmm0
	addsd	%xmm13, %xmm0		// uR + cR
	maxsd	%xmm0, %xmm1	
	movsd	%xmm1, 8(%rsp)		// SR

	// u2L = uL^2 + vL^2 + wL^2
	movsd	8(%r8), %xmm0
	mulsd	%xmm0, %xmm0		// uL^2
	movsd	16(%r8), %xmm1
	mulsd	%xmm1, %xmm1		// vL^2
	addsd	%xmm1, %xmm0
	movsd	24(%r8), %xmm1
	mulsd	%xmm1, %xmm1		// wL^2
	addsd	%xmm1, %xmm0		// u2L

	// UL array at 16(%rsp)
	movsd	0(%r8), %xmm1		// rL
	movsd	%xmm1, 16(%rsp)		// UL[0]
	mulsd	8(%r8), %xmm1		// rL*uL
	movsd	%xmm1, 24(%rsp)		// UL[1]
	movsd	0(%r8), %xmm1
	mulsd	16(%r8), %xmm1		// rL*vL
	movsd	%xmm1, 32(%rsp)		// UL[2]
	movsd	0(%r8), %xmm1
	mulsd	24(%r8), %xmm1		// rL*wL
	movsd	%xmm1, 40(%rsp)		// UL[3]
	movsd	%xmm0, %xmm1
	mulsd	0(%r8), %xmm1		// rL*u2L
	movapd	%xmm13, %xmm2		// reload 0.5
	mov	$0x3fe0000000000000, %rax
	movq	%rax, %xmm2
	mulsd	%xmm2, %xmm1		// 0.5*rL*u2L
	addsd	48(%r8), %xmm1		// + eL
	movsd	%xmm1, 48(%rsp)		// UL[4]

	// u2R
	movsd	8(%r9), %xmm0
	mulsd	%xmm0, %xmm0		// uR^2
	movsd	16(%r9), %xmm1
	mulsd	%xmm1, %xmm1		// vR^2
	addsd	%xmm1, %xmm0
	movsd	24(%r9), %xmm1
	mulsd	%xmm1, %xmm1		// wR^2
	addsd	%xmm1, %xmm0		// u2R

	// UR array at 56(%rsp)
	movsd	0(%r9), %xmm1		// rR
	movsd	%xmm1, 56(%rsp)		// UR[0]
	mulsd	8(%r9), %xmm1		// rR*uR
	movsd	%xmm1, 64(%rsp)		// UR[1]
	movsd	0(%r9), %xmm1
	mulsd	16(%r9), %xmm1		// rR*vR
	movsd	%xmm1, 72(%rsp)		// UR[2]
	movsd	0(%r9), %xmm1
	mulsd	24(%r9), %xmm1		// rR*wR
	movsd	%xmm1, 80(%rsp)		// UR[3]
	movsd	%xmm0, %xmm1
	mulsd	0(%r9), %xmm1		// rR*u2R
	mov	$0x3fe0000000000000, %rax
	movq	%rax, %xmm2		// 0.5
	mulsd	%xmm2, %xmm1		// 0.5*rR*u2R
	addsd	48(%r9), %xmm1		// + eR
	movsd	%xmm1, 88(%rsp)		// UR[4]

	// FL array at 96(%rsp)
	movsd	0(%r8), %xmm0		// rL
	mulsd	8(%r8), %xmm0		// rL*uL
	movsd	%xmm0, 96(%rsp)		// FL[0]
	mulsd	8(%r8), %xmm0		// FL[0]*uL
	addsd	32(%r8), %xmm0		// + pL
	movsd	%xmm0, 104(%rsp)	// FL[1]
	movsd	96(%rsp), %xmm0
	mulsd	16(%r8), %xmm0
	movsd	%xmm0, 112(%rsp)	// FL[2]
	movsd	96(%rsp), %xmm0
	mulsd	24(%r8), %xmm0
	movsd	%xmm0, 120(%rsp)	// FL[3]
	movsd	48(%rsp), %xmm0		// UL[4]
	addsd	32(%r8), %xmm0		// UL[4]+pL
	mulsd	8(%r8), %xmm0		// *uL
	movsd	%xmm0, 128(%rsp)	// FL[4]

	// FR array at 136(%rsp)
	movsd	0(%r9), %xmm0		// rR
	mulsd	8(%r9), %xmm0		// rR*uR
	movsd	%xmm0, 136(%rsp)	// FR[0]
	mulsd	8(%r9), %xmm0		// FR[0]*uR
	addsd	32(%r9), %xmm0		// + pR
	movsd	%xmm0, 144(%rsp)	// FR[1]
	movsd	136(%rsp), %xmm0
	mulsd	16(%r9), %xmm0
	movsd	%xmm0, 152(%rsp)	// FR[2]
	movsd	136(%rsp), %xmm0
	mulsd	24(%r9), %xmm0
	movsd	%xmm0, 160(%rsp)	// FR[3]
	movsd	88(%rsp), %xmm0		// UR[4]
	addsd	32(%r9), %xmm0		// UR[4]+pR
	mulsd	8(%r9), %xmm0		// *uR
	movsd	%xmm0, 168(%rsp)	// FR[4]

	// Check hybrid condition
	cmpq	$0, %r13
	je	L_not_hybrid

	// Check shock[f] || shock[f+1]
	mov	%r12, %rax
	mov	(%rax,%r15,8), %rdx	// shock[f]
	mov	8(%rax,%r15,8), %rcx	// shock[f+1]
	or	%rcx, %rdx
	je	L_not_hybrid

	// Hybrid path
	movsd	0(%rsp), %xmm0		// SL
	comisd	%xmm14, %xmm0		// compare with 0.0
	ja	L_hybrid_FL

	movsd	8(%rsp), %xmm0		// SR
	comisd	%xmm14, %xmm0
	jb	L_hybrid_FR

	// HLL flux: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	movsd	8(%rsp), %xmm0		// SR
	subsd	0(%rsp), %xmm0		// SR-SL
	movsd	%xmm0, 176(%rsp)	// save denom

	// Compute for each v=0..4
	xor	%eax, %eax
L_hybrid_loop:
	// Calculate SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])
	movsd	8(%rsp), %xmm0		// SR
	mulsd	96(%rsp,%rax,8), %xmm0	// SR*FL[v]
	movsd	0(%rsp), %xmm1		// SL
	mulsd	136(%rsp,%rax,8), %xmm1	// SL*FR[v]
	subsd	%xmm1, %xmm0		// SR*FL - SL*FR
	movsd	8(%rsp), %xmm1		// SR
	mulsd	0(%rsp), %xmm1		// SR*SL
	movsd	56(%rsp,%rax,8), %xmm2	// UR[v]
	subsd	16(%rsp,%rax,8), %xmm2	// UR-UL
	mulsd	%xmm1, %xmm2		// SR*SL*(UR-UL)
	addsd	%xmm2, %xmm0		// numerator
	divsd	176(%rsp), %xmm0	// / (SR-SL)
	movsd	%xmm0, (%r10,%rax,8)	// F[v]
	inc	%rax
	cmp	$5, %rax
	jl	L_hybrid_loop
	jmp	L_next_f

L_hybrid_FL:
	// F[v] = FL[v]
	mov	$5, %ecx
	lea	96(%rsp), %rsi
	mov	%r10, %rdi
L_copy_fl:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%ecx
	jnz	L_copy_fl
	jmp	L_next_f

L_hybrid_FR:
	// F[v] = FR[v]
	mov	$5, %ecx
	lea	136(%rsp), %rsi
	mov	%r10, %rdi
L_copy_fr:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%ecx
	jnz	L_copy_fr
	jmp	L_next_f

L_not_hybrid:
	// Check SL >= 0
	movsd	0(%rsp), %xmm0		// SL
	comisd	%xmm14, %xmm0
	jae	L_flux_FL

	// Compute qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
	movsd	0(%r9), %xmm0		// rR
	mulsd	8(%r9), %xmm0		// rR*uR
	movsd	8(%rsp), %xmm1		// SR
	subsd	8(%r9), %xmm1		// SR-uR
	mulsd	%xmm1, %xmm0		// rR*uR*(SR-uR)

	movsd	0(%r8), %xmm1		// rL
	mulsd	8(%r8), %xmm1		// rL*uL
	movsd	0(%rsp), %xmm2		// SL
	subsd	8(%r8), %xmm2		// SL-uL
	mulsd	%xmm1, %xmm2		// rL*uL*(SL-uL)

	subsd	%xmm2, %xmm0		// first part
	addsd	32(%r8), %xmm0		// +pL
	subsd	32(%r9), %xmm0		// -pR
	movsd	%xmm0, 184(%rsp)	// numerator

	// denominator
	movsd	0(%r9), %xmm0		// rR
	movsd	8(%rsp), %xmm1		// SR
	subsd	8(%r9), %xmm1		// SR-uR
	mulsd	%xmm0, %xmm1		// rR*(SR-uR)
	movsd	0(%r8), %xmm0		// rL
	movsd	0(%rsp), %xmm2		// SL
	subsd	8(%r8), %xmm2		// SL-uL
	mulsd	%xmm0, %xmm2		// rL*(SL-uL)
	subsd	%xmm2, %xmm1		// denom
	movsd	%xmm1, 192(%rsp)	// denom

	// qs = numerator / denom
	movsd	184(%rsp), %xmm0
	divsd	192(%rsp), %xmm0
	movsd	%xmm0, 200(%rsp)	// qs

	// ps = rL*nL*(qs-uL) + pL
	movsd	0(%r8), %xmm0		// rL
	movsd	0(%rsp), %xmm1		// SL
	subsd	8(%r8), %xmm1		// nL=SL-uL
	mulsd	%xmm0, %xmm1		// rL*nL
	movsd	%xmm1, 208(%rsp)	// rL*nL

	movsd	200(%rsp), %xmm0	// qs
	subsd	8(%r8), %xmm0		// qs-uL
	mulsd	%xmm1, %xmm0		// rL*nL*(qs-uL)
	addsd	32(%r8), %xmm0		// +pL
	movsd	%xmm0, 216(%rsp)	// ps

	// Check qs
	movsd	200(%rsp), %xmm0
	comisd	%xmm14, %xmm0
	jl	L_qs_negative

	// qs >= 0: use L side
	movsd	0(%rsp), %xmm0		// SL
	movsd	%xmm0, 224(%rsp)	// S = SL

	// Compute nL/dL
	movsd	0(%rsp), %xmm1		// SL
	subsd	8(%r8), %xmm1		// nL
	movsd	0(%rsp), %xmm2		// SL
	subsd	200(%rsp), %xmm2	// dL
	movsd	%xmm1, 232(%rsp)	// nL
	divsd	%xmm2, %xmm1		// nL/dL
	movsd	%xmm1, 240(%rsp)	// nL/dL

	// US array at 248(%rsp)
	movsd	16(%rsp), %xmm0	// UL[0]
	mulsd	%xmm1, %xmm0		// UL[0]*nL/dL
	movsd	%xmm0, 248(%rsp)	// US[0]
	mulsd	200(%rsp), %xmm0	// *qs
	movsd	%xmm0, 256(%rsp)	// US[1]
	movsd	32(%rsp), %xmm0	// UL[2]
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, 264(%rsp)	// US[2]
	movsd	40(%rsp), %xmm0	// UL[3]
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, 272(%rsp)	// US[3]
	movsd	48(%rsp), %xmm0	// UL[4]
	mulsd	%xmm1, %xmm0		// UL[4]*nL/dL
	movsd	216(%rsp), %xmm1	// ps
	mulsd	200(%rsp), %xmm1	// ps*qs
	movsd	32(%r8), %xmm2		// pL
	mulsd	8(%r8), %xmm2		// pL*uL
	subsd	%xmm2, %xmm1		// ps*qs - pL*uL
	divsd	232(%rsp), %xmm1	// /nL
	mulsd	240(%rsp), %xmm1	// * (nL/dL) = /dL
	addsd	%xmm1, %xmm0		// + UL[4]*nL/dL
	movsd	%xmm0, 280(%rsp)	// US[4]

	// F[v] = FL[v] + S*(US[v] - UL[v])
	movsd	224(%rsp), %xmm0	// S
	mov	$5, %ecx
	xor	%eax, %eax
L_us_l_loop:
	movsd	248(%rsp,%rax,8), %xmm1	// US[v]
	subsd	16(%rsp,%rax,8), %xmm1	// US-UL
	mulsd	%xmm0, %xmm1		// S*(US-UL)
	addsd	96(%rsp,%rax,8), %xmm1	// +FL[v]
	movsd	%xmm1, (%r10,%rax,8)	// F[v]
	inc	%rax
	cmp	$5, %rax
	jl	L_us_l_loop
	jmp	L_next_f

L_qs_negative:
	// Check SR >= 0
	movsd	8(%rsp), %xmm0		// SR
	comisd	%xmm14, %xmm0
	jl	L_flux_FR

	// Use R side
	movsd	8(%rsp), %xmm0		// SR
	movsd	%xmm0, 224(%rsp)	// S = SR

	// Compute nR/dR
	movsd	8(%rsp), %xmm1		// SR
	subsd	8(%r9), %xmm1		// nR
	movsd	8(%rsp), %xmm2		// SR
	subsd	200(%rsp), %xmm2	// dR
	movsd	%xmm1, 232(%rsp)	// nR
	divsd	%xmm2, %xmm1		// nR/dR
	movsd	%xmm1, 240(%rsp)	// nR/dR

	// US array at 248(%rsp)
	movsd	56(%rsp), %xmm0	// UR[0]
	mulsd	%xmm1, %xmm0		// UR[0]*nR/dR
	movsd	%xmm0, 248(%rsp)	// US[0]
	mulsd	200(%rsp), %xmm0	// *qs
	movsd	%xmm0, 256(%rsp)	// US[1]
	movsd	72(%rsp), %xmm0	// UR[2]
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, 264(%rsp)	// US[2]
	movsd	80(%rsp), %xmm0	// UR[3]
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, 272(%rsp)	// US[3]
	movsd	88(%rsp), %xmm0	// UR[4]
	mulsd	%xmm1, %xmm0		// UR[4]*nR/dR
	movsd	216(%rsp), %xmm1	// ps
	mulsd	200(%rsp), %xmm1	// ps*qs
	movsd	32(%r9), %xmm2		// pR
	mulsd	8(%r9), %xmm2		// pR*uR
	subsd	%xmm2, %xmm1		// ps*qs - pR*uR
	divsd	232(%rsp), %xmm1	// /nR
	mulsd	240(%rsp), %xmm1	// * (nR/dR) = /dR
	addsd	%xmm1, %xmm0		// + UR[4]*nR/dR
	movsd	%xmm0, 280(%rsp)	// US[4]

	// F[v] = FR[v] + S*(US[v] - UR[v])
	movsd	224(%rsp), %xmm0	// S
	mov	$5, %ecx
	xor	%eax, %eax
L_us_r_loop:
	movsd	248(%rsp,%rax,8), %xmm1	// US[v]
	subsd	56(%rsp,%rax,8), %xmm1	// US-UR
	mulsd	%xmm0, %xmm1		// S*(US-UR)
	addsd	136(%rsp,%rax,8), %xmm1	// +FR[v]
	movsd	%xmm1, (%r10,%rax,8)	// F[v]
	inc	%rax
	cmp	$5, %rax
	jl	L_us_r_loop
	jmp	L_next_f

L_flux_FL:
	// F[v] = FL[v]
	mov	$5, %ecx
	lea	96(%rsp), %rsi
	mov	%r10, %rdi
L_copy_fl2:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%ecx
	jnz	L_copy_fl2
	jmp	L_next_f

L_flux_FR:
	// F[v] = FR[v]
	mov	$5, %ecx
	lea	136(%rsp), %rsi
	mov	%r10, %rdi
L_copy_fr2:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%ecx
	jnz	L_copy_fr2
	jmp	L_next_f

L_next_f:
	inc	%r15
	jmp	L_loop_f

L_done:
	add	$512, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
