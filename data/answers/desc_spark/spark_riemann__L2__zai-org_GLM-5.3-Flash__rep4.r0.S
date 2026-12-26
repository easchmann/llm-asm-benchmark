# spark_riemann — HLLC Riemann solver with HLLE switch (scalar AVX)
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# System V AMD64: n=%rdi, qm=%rsi, qp=%rdx, shock=%rcx, hybrid=%r8,
#                 tiny=%xmm0, flux=%r9

	.set FO_FL,  0			# F_L   (5 doubles)
	.set FO_FR, 40			# F_R   (5 doubles)
	.set FO_UL, 80			# U_L   (5 doubles)
	.set FO_UR, 120			# U_R   (5 doubles)
	.set FO_USL, 160		# U*_L  (5 doubles)
	.set FO_USR, 200		# U*_R  (5 doubles)
	.set FO_SL, 240			# S_L
	.set FO_SR, 248			# S_R
	.set FO_QS, 256			# q*
	.set FO_PS, 264			# p*
	.set FO_NL, 272			# N_L = S_L - u_L
	.set FO_NR, 280			# N_R = S_R - u_R
	.set FO_DL, 288			# D_L = S_L - q*
	.set FO_DR, 296			# D_R = S_R - q*
	.set FO_CL, 304			# c_L
	.set FO_CR, 312			# c_R
	.set FO_HC, 320			# F_HLLC (5 doubles)
	.set FO_HE, 360			# F_HLLE (5 doubles)
	.set FRAME, 400

	.macro CPY5 src, dst		# copy 5 doubles on stack
	vmovups \src(%rsp), %xmm0
	vmovups %xmm0, \dst(%rsp)
	vmovups \src+16(%rsp), %xmm0
	vmovups %xmm0, \dst+16(%rsp)
	vmovsd \src+32(%rsp), %xmm0
	vmovsd %xmm0, \dst+32(%rsp)
	.endm

	.text
	.p2align 4
	.globl spark_riemann
	.type spark_riemann, @function
spark_riemann:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $FRAME, %rsp

	vxorps %xmm13, %xmm13, %xmm13	# 0.0
	vmovsd .Lhalf(%rip), %xmm14	# 0.5
	vmovaps %xmm0, %xmm15		# xmm15 = tiny

	mov %rdi, %rbx
	inc %rbx			# face count = n+1
	mov %rdx, %r12			# r12 = qp + 56*f       (left state of face f)
	mov %rsi, %r13
	add $56, %r13			# r13 = qm + 56*f + 56  (right state of face f)
	mov %rcx, %r14			# r14 = shock + 8*f
	mov %r9, %r15			# r15 = flux + 40*f
	mov %r8, %rsi			# hybrid (kept safe in %rsi)

.face_loop:
	# ------------------------------------------------------------------
	# guard: if (0 < rho_s < tau) or (0 < p_s < tau) for either side -> 0
	# ------------------------------------------------------------------
	vmovsd (%r12), %xmm0		# rho_L
	vmovsd 32(%r12), %xmm4		# p_L
	vcomisd %xmm13, %xmm0
	seta %al			# rho_L > 0
	vcomisd %xmm15, %xmm0
	setb %cl			# rho_L < tau
	and %cl, %al
	vcomisd %xmm13, %xmm4
	seta %dl			# p_L > 0
	vcomisd %xmm15, %xmm4
	setb %cl			# p_L < tau
	and %cl, %dl
	or %dl, %al
	movzbl %al, %r10d

	vmovsd (%r13), %xmm0		# rho_R
	vmovsd 32(%r13), %xmm4		# p_R
	vcomisd %xmm13, %xmm0
	seta %al
	vcomisd %xmm15, %xmm0
	setb %cl
	and %cl, %al
	vcomisd %xmm13, %xmm4
	seta %dl
	vcomisd %xmm15, %xmm4
	setb %cl
	and %cl, %dl
	or %dl, %al
	movzbl %al, %r11d

	mov %r10, %rax
	or %r11, %rax
	jne .Lzero

	# ------------------------------------------------------------------
	# left state L  (cell f-1, stored in qp)
	# ------------------------------------------------------------------
	vmovsd (%r12), %xmm0		# rho_L
	vmovsd 8(%r12), %xmm1		# u_L
	vmovsd 16(%r12), %xmm2		# v_L
	vmovsd 24(%r12), %xmm3		# w_L
	vmovsd 32(%r12), %xmm4		# p_L
	vmovsd 40(%r12), %xmm5		# gamma_L
	vmovsd 48(%r12), %xmm6		# eps_L

	vmulsd %xmm1, %xmm1, %xmm7	# u^2
	vmulsd %xmm2, %xmm2, %xmm8	# v^2
	vmulsd %xmm3, %xmm3, %xmm9	# w^2
	vaddsd %xmm8, %xmm7, %xmm7
	vaddsd %xmm9, %xmm7, %xmm7	# |u|^2
	vmulsd %xmm0, %xmm7, %xmm8	# rho*|u|^2
	vmulsd %xmm14, %xmm8, %xmm8	# 0.5*rho*|u|^2
	vaddsd %xmm6, %xmm8, %xmm8	# E_L

	vmulsd %xmm1, %xmm0, %xmm9	# rho*u
	vmulsd %xmm2, %xmm0, %xmm10	# rho*v
	vmulsd %xmm3, %xmm0, %xmm11	# rho*w

	vmovsd %xmm0, FO_UL(%rsp)
	vmovsd %xmm9, FO_UL+8(%rsp)
	vmovsd %xmm10, FO_UL+16(%rsp)
	vmovsd %xmm11, FO_UL+24(%rsp)
	vmovsd %xmm8, FO_UL+32(%rsp)

	vmovsd %xmm9, FO_FL(%rsp)				# F_L[0] = rho*u
	vmulsd %xmm1, %xmm9, %xmm12
	vaddsd %xmm4, %xmm12, %xmm12
	vmovsd %xmm12, FO_FL+8(%rsp)				# F_L[1] = rho*u^2+p
	vmulsd %xmm2, %xmm9, %xmm12
	vmovsd %xmm12, FO_FL+16(%rsp)				# F_L[2] = rho*u*v
	vmulsd %xmm3, %xmm9, %xmm12
	vmovsd %xmm12, FO_FL+24(%rsp)				# F_L[3] = rho*u*w
	vaddsd %xmm4, %xmm8, %xmm12
	vmulsd %xmm1, %xmm12, %xmm12
	vmovsd %xmm12, FO_FL+32(%rsp)				# F_L[4] = (E+p)*u

	vmulsd %xmm4, %xmm5, %xmm6	# gamma*p
	vdivsd %xmm0, %xmm6, %xmm6	# a^2
	vsqrtsd %xmm6, %xmm6, %xmm6	# c_L
	vmovsd %xmm6, FO_CL(%rsp)

	# ------------------------------------------------------------------
	# right state R  (cell f, stored in qm)
	# ------------------------------------------------------------------
	vmovsd (%r13), %xmm0		# rho_R
	vmovsd 8(%r13), %xmm1		# u_R
	vmovsd 16(%r13), %xmm2		# v_R
	vmovsd 24(%r13), %xmm3		# w_R
	vmovsd 32(%r13), %xmm4		# p_R
	vmovsd 40(%r13), %xmm5		# gamma_R
	vmovsd 48(%r13), %xmm6		# eps_R

	vmulsd %xmm1, %xmm1, %xmm7
	vmulsd %xmm2, %xmm2, %xmm8
	vmulsd %xmm3, %xmm3, %xmm9
	vaddsd %xmm8, %xmm7, %xmm7
	vaddsd %xmm9, %xmm7, %xmm7
	vmulsd %xmm0, %xmm7, %xmm8
	vmulsd %xmm14, %xmm8, %xmm8
	vaddsd %xmm6, %xmm8, %xmm8	# E_R

	vmulsd %xmm1, %xmm0, %xmm9
	vmulsd %xmm2, %xmm0, %xmm10
	vmulsd %xmm3, %xmm0, %xmm11

	vmovsd %xmm0, FO_UR(%rsp)
	vmovsd %xmm9, FO_UR+8(%rsp)
	vmovsd %xmm10, FO_UR+16(%rsp)
	vmovsd %xmm11, FO_UR+24(%rsp)
	vmovsd %xmm8, FO_UR+32(%rsp)

	vmovsd %xmm9, FO_FR(%rsp)
	vmulsd %xmm1, %xmm9, %xmm12
	vaddsd %xmm4, %xmm12, %xmm12
	vmovsd %xmm12, FO_FR+8(%rsp)
	vmulsd %xmm2, %xmm9, %xmm12
	vmovsd %xmm12, FO_FR+16(%rsp)
	vmulsd %xmm3, %xmm9, %xmm12
	vmovsd %xmm12, FO_FR+24(%rsp)
	vaddsd %xmm4, %xmm8, %xmm12
	vmulsd %xmm1, %xmm12, %xmm12
	vmovsd %xmm12, FO_FR+32(%rsp)

	vmulsd %xmm4, %xmm5, %xmm6
	vdivsd %xmm0, %xmm6, %xmm6
	vsqrtsd %xmm6, %xmm6, %xmm6	# c_R
	vmovsd %xmm6, FO_CR(%rsp)

	# ------------------------------------------------------------------
	# S_L = min(u_L-c_L, u_R-c_R);  S_R = max(u_L+c_L, u_R+c_R)
	# ------------------------------------------------------------------
	vmovsd 8(%r12), %xmm0		# u_L
	vmovsd FO_CL(%rsp), %xmm1	# c_L
	vmovsd 8(%r13), %xmm2		# u_R
	vmovsd FO_CR(%rsp), %xmm3	# c_R
	vsubsd %xmm1, %xmm0, %xmm4	# u_L-c_L
	vsubsd %xmm3, %xmm2, %xmm5	# u_R-c_R
	vminsd %xmm5, %xmm4, %xmm6	# S_L
	vaddsd %xmm1, %xmm0, %xmm4	# u_L+c_L
	vaddsd %xmm3, %xmm2, %xmm5	# u_R+c_R
	vmaxsd %xmm5, %xmm4, %xmm7	# S_R
	vmovsd %xmm6, FO_SL(%rsp)
	vmovsd %xmm7, FO_SR(%rsp)

	# ------------------------------------------------------------------
	# q* = (rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R)
	#      / (rho_R*N_R - rho_L*N_L)
	# ------------------------------------------------------------------
	vmovsd FO_SL(%rsp), %xmm0
	vmovsd FO_SR(%rsp), %xmm1
	vmovsd 8(%r12), %xmm2		# u_L
	vmovsd 8(%r13), %xmm3		# u_R
	vsubsd %xmm2, %xmm0, %xmm4	# N_L
	vsubsd %xmm3, %xmm1, %xmm5	# N_R
	vmovsd %xmm4, FO_NL(%rsp)
	vmovsd %xmm5, FO_NR(%rsp)
	vmulsd %xmm5, %xmm3, %xmm6	# u_R*N_R
	vmulsd %xmm4, %xmm2, %xmm7	# u_L*N_L
	vmovsd (%r13), %xmm8		# rho_R
	vmulsd %xmm6, %xmm8, %xmm9	# rho_R*u_R*N_R
	vmulsd %xmm5, %xmm8, %xmm10	# rho_R*N_R
	vmovsd (%r12), %xmm11		# rho_L
	vmulsd %xmm7, %xmm11, %xmm12	# rho_L*u_L*N_L
	vsubsd %xmm12, %xmm9, %xmm9
	vmovsd 32(%r12), %xmm12		# p_L
	vaddsd %xmm12, %xmm9, %xmm9
	vmovsd 32(%r13), %xmm12		# p_R
	vsubsd %xmm12, %xmm9, %xmm9	# numerator
	vmulsd %xmm4, %xmm11, %xmm12	# rho_L*N_L
	vsubsd %xmm12, %xmm10, %xmm10	# denominator
	vdivsd %xmm10, %xmm9, %xmm2	# q*
	vmovsd %xmm2, FO_QS(%rsp)

	# p* = rho_L*N_L*(q* - u_L) + p_L
	vmovsd 8(%r12), %xmm3		# u_L
	vsubsd %xmm3, %xmm2, %xmm4	# q*-u_L
	vmovsd (%r12), %xmm5		# rho_L
	vmovsd FO_NL(%rsp), %xmm6
	vmulsd %xmm6, %xmm5, %xmm5	# rho_L*N_L
	vmulsd %xmm4, %xmm5, %xmm5
	vmovsd 32(%r12), %xmm7		# p_L
	vaddsd %xmm7, %xmm5, %xmm5
	vmovsd %xmm5, FO_PS(%rsp)

	# D_L = S_L - q* ;  D_R = S_R - q*
	vmovsd FO_SL(%rsp), %xmm0
	vsubsd %xmm2, %xmm0, %xmm0
	vmovsd %xmm0, FO_DL(%rsp)
	vmovsd FO_SR(%rsp), %xmm1
	vsubsd %xmm2, %xmm1, %xmm1
	vmovsd %xmm1, FO_DR(%rsp)

	# ------------------------------------------------------------------
	# U*_L
	# ------------------------------------------------------------------
	vmovsd (%r12), %xmm0		# rho_L
	vmovsd FO_NL(%rsp), %xmm1	# N_L
	vmulsd %xmm1, %xmm0, %xmm2	# rho_L*N_L
	vdivsd FO_DL(%rsp), %xmm2, %xmm3	# rho*_L
	vmovsd FO_QS(%rsp), %xmm4	# q*
	vmulsd %xmm4, %xmm3, %xmm5	# U*_L[1]
	vmovsd 16(%r12), %xmm6		# v_L
	vmulsd %xmm6, %xmm3, %xmm7	# U*_L[2]
	vmovsd 24(%r12), %xmm8		# w_L
	vmulsd %xmm8, %xmm3, %xmm9	# U*_L[3]
	vmovsd FO_UL+32(%rsp), %xmm10	# E_L
	vmulsd %xmm1, %xmm10, %xmm10	# E_L*N_L
	vmovsd FO_PS(%rsp), %xmm11	# p*
	vmulsd %xmm4, %xmm11, %xmm11	# p* q*
	vaddsd %xmm11, %xmm10, %xmm10
	vmovsd 32(%r12), %xmm12		# p_L
	vmovsd 8(%r12), %xmm6		# u_L
	vmulsd %xmm6, %xmm12, %xmm12	# p_L*u_L
	vsubsd %xmm12, %xmm10, %xmm10
	vdivsd FO_DL(%rsp), %xmm10, %xmm10	# U*_L[4]
	vmovsd %xmm3, FO_USL(%rsp)
	vmovsd %xmm5, FO_USL+8(%rsp)
	vmovsd %xmm7, FO_USL+16(%rsp)
	vmovsd %xmm9, FO_USL+24(%rsp)
	vmovsd %xmm10, FO_USL+32(%rsp)

	# ------------------------------------------------------------------
	# U*_R
	# ------------------------------------------------------------------
	vmovsd (%r13), %xmm0		# rho_R
	vmovsd FO_NR(%rsp), %xmm1	# N_R
	vmulsd %xmm1, %xmm0, %xmm2
	vdivsd FO_DR(%rsp), %xmm2, %xmm3	# rho*_R
	vmovsd FO_QS(%rsp), %xmm4	# q*
	vmulsd %xmm4, %xmm3, %xmm5	# U*_R[1]
	vmovsd 16(%r13), %xmm6		# v_R
	vmulsd %xmm6, %xmm3, %xmm7	# U*_R[2]
	vmovsd 24(%r13), %xmm8		# w_R
	vmulsd %xmm8, %xmm3, %xmm9	# U*_R[3]
	vmovsd FO_UR+32(%rsp), %xmm10	# E_R
	vmulsd %xmm1, %xmm10, %xmm10	# E_R*N_R
	vmovsd FO_PS(%rsp), %xmm11	# p*
	vmulsd %xmm4, %xmm11, %xmm11	# p* q*
	vaddsd %xmm11, %xmm10, %xmm10
	vmovsd 32(%r13), %xmm12		# p_R
	vmovsd 8(%r13), %xmm6		# u_R
	vmulsd %xmm6, %xmm12, %xmm12	# p_R*u_R
	vsubsd %xmm12, %xmm10, %xmm10
	vdivsd FO_DR(%rsp), %xmm10, %xmm10	# U*_R[4]
	vmovsd %xmm3, FO_USR(%rsp)
	vmovsd %xmm5, FO_USR+8(%rsp)
	vmovsd %xmm7, FO_USR+16(%rsp)
	vmovsd %xmm9, FO_USR+24(%rsp)
	vmovsd %xmm10, FO_USR+32(%rsp)

	# ------------------------------------------------------------------
	# F_HLLC
	# ------------------------------------------------------------------
	vmovsd FO_SL(%rsp), %xmm0
	vcomisd %xmm13, %xmm0
	jae .Lhc_fl			# S_L >= 0 -> F_L
	vmovsd FO_QS(%rsp), %xmm1
	vcomisd %xmm13, %xmm1
	jae .Lhc_ls			# S_L < 0, q* >= 0 -> star L
	vmovsd FO_SR(%rsp), %xmm2
	vcomisd %xmm13, %xmm2
	jae .Lhc_rs			# S_L < 0, q* < 0, S_R >= 0 -> star R
	CPY5 FO_FR, FO_HC		# otherwise -> F_R
	jmp .Lhc_done
.Lhc_fl:
	CPY5 FO_FL, FO_HC
	jmp .Lhc_done
.Lhc_ls:
	lea FO_FL(%rsp), %rax
	lea FO_USL(%rsp), %rdx
	lea FO_UL(%rsp), %rcx
	lea FO_HC(%rsp), %r8
	vmovsd FO_SL(%rsp), %xmm0	# S_L
	mov $5, %r10
.Lhc_ls1:
	vmovsd (%rax), %xmm1
	vmovsd (%rdx), %xmm2
	vmovsd (%rcx), %xmm3
	vsubsd %xmm3, %xmm2, %xmm2	# U*_L[k]-U_L[k]
	vmulsd %xmm0, %xmm2, %xmm2	# * S_L
	vaddsd %xmm2, %xmm1, %xmm1	# F_L[k] + ...
	vmovsd %xmm1, (%r8)
	add $8, %rax
	add $8, %rdx
	add $8, %rcx
	add $8, %r8
	dec %r10
	jnz .Lhc_ls1
	jmp .Lhc_done
.Lhc_rs:
	lea FO_FR(%rsp), %rax
	lea FO_USR(%rsp), %rdx
	lea FO_UR(%rsp), %rcx
	lea FO_HC(%rsp), %r8
	vmovsd FO_SR(%rsp), %xmm0	# S_R
	mov $5, %r10
.Lhc_rs1:
	vmovsd (%rax), %xmm1
	vmovsd (%rdx), %xmm2
	vmovsd (%rcx), %xmm3
	vsubsd %xmm3, %xmm2, %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd %xmm1, (%r8)
	add $8, %rax
	add $8, %rdx
	add $8, %rcx
	add $8, %r8
	dec %r10
	jnz .Lhc_rs1
.Lhc_done:

	# ------------------------------------------------------------------
	# F_HLLE
	# ------------------------------------------------------------------
	vmovsd FO_SL(%rsp), %xmm0
	vcomisd %xmm13, %xmm0
	ja .Lhe_fl			# S_L > 0 -> F_L
	vmovsd FO_SR(%rsp), %xmm1
	vcomisd %xmm13, %xmm1
	jb .Lhe_fr			# S_L <= 0, S_R < 0 -> F_R
	vmulsd %xmm0, %xmm1, %xmm2	# S_R*S_L
	vsubsd %xmm0, %xmm1, %xmm3	# S_R - S_L
	lea FO_FL(%rsp), %rax
	lea FO_FR(%rsp), %rdx
	lea FO_UR(%rsp), %rcx
	lea FO_UL(%rsp), %r8
	lea FO_HE(%rsp), %r9
	mov $5, %r10
.Lhe_mix:
	vmovsd (%rax), %xmm4		# F_L[k]
	vmulsd %xmm1, %xmm4, %xmm4	# * S_R
	vmovsd (%rdx), %xmm5		# F_R[k]
	vmulsd %xmm0, %xmm5, %xmm5	# * S_L
	vsubsd %xmm5, %xmm4, %xmm4
	vmovsd (%rcx), %xmm6		# U_R[k]
	vmovsd (%r8), %xmm7		# U_L[k]
	vsubsd %xmm7, %xmm6, %xmm6
	vmulsd %xmm2, %xmm6, %xmm6	# * S_R*S_L
	vaddsd %xmm6, %xmm4, %xmm4
	vdivsd %xmm3, %xmm4, %xmm4	# / (S_R-S_L)
	vmovsd %xmm4, (%r9)
	add $8, %rax
	add $8, %rdx
	add $8, %rcx
	add $8, %r8
	add $8, %r9
	dec %r10
	jnz .Lhe_mix
	jmp .Lsel
.Lhe_fl:
	CPY5 FO_FL, FO_HE
	jmp .Lsel
.Lhe_fr:
	CPY5 FO_FR, FO_HE

	# ------------------------------------------------------------------
	# selection: HLLE if hybrid != 0 and shock[f] | shock[f+1] != 0
	# ------------------------------------------------------------------
.Lsel:
	test %rsi, %rsi
	jz .Luse_h
	mov (%r14), %rax		# shock flag of cell f-1
	or 8(%r14), %rax		# shock flag of cell f
	jz .Luse_h
	vmovups FO_HE(%rsp), %xmm0
	vmovups %xmm0, (%r15)
	vmovups FO_HE+16(%rsp), %xmm0
	vmovups %xmm0, 16(%r15)
	vmovsd FO_HE+32(%rsp), %xmm0
	vmovsd %xmm0, 32(%r15)
	jmp .Ladv
.Luse_h:
	vmovups FO_HC(%rsp), %xmm0
	vmovups %xmm0, (%r15)
	vmovups FO_HC+16(%rsp), %xmm0
	vmovups %xmm0, 16(%r15)
	vmovsd FO_HC+32(%rsp), %xmm0
	vmovsd %xmm0, 32(%r15)

.Ladv:
	add $56, %r12
	add $56, %r13
	add $8, %r14
	add $40, %r15
	dec %rbx
	jnz .face_loop

	add $FRAME, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

.Lzero:
	vxorps %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%r15)
	vmovsd %xmm0, 8(%r15)
	vmovsd %xmm0, 16(%r15)
	vmovsd %xmm0, 24(%r15)
	vmovsd %xmm0, 32(%r15)
	jmp .Ladv

	.size spark_riemann, .-spark_riemann

	.section .rodata
	.p2align 3
.Lhalf:
	.double 0.5
