# spark_riemann: SPARK-style Riemann solver (HLLE/HLLC) for n+1 faces.
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux

	.equ RHOL, 0
	.equ RHOR, 8
	.equ UL, 16
	.equ UR, 24
	.equ VL, 32
	.equ VR, 40
	.equ WL, 48
	.equ WR, 56
	.equ PL, 64
	.equ PR, 72
	.equ CL, 80
	.equ CR, 88
	.equ SL, 96
	.equ SR, 104
	.equ EL, 112
	.equ ER, 120
	.equ QS, 128
	.equ PS, 136
	.equ RHOK, 144
	.equ UK, 152
	.equ VK, 160
	.equ WK, 168
	.equ PK, 176
	.equ EK, 184
	.equ SK, 192
	.equ DD, 200
	.equ ULA, 256
	.equ URA, 296
	.equ FLA, 336
	.equ FRA, 376
	.equ FOA, 416
	.equ USA, 456
	.equ FRAME, 512

	.section .rodata
	.align 8
half:	.double 0.5

	.text
	.globl spark_riemann
	.type spark_riemann, @function

# SIDE B, RS, US, VS, WS, PS_, ES, CS
# Loads one side's primitives from the state at %B, stores them in slots,
# and computes sound speed (CS) and total energy (ES).
	.macro SIDE B, RS, US, VS, WS, PS_, ES, CS
	movsd 0(%\B), %xmm0
	movsd %xmm0, \RS(%rsp)
	movsd 8(%\B), %xmm1
	movsd %xmm1, \US(%rsp)
	movsd 16(%\B), %xmm2
	movsd %xmm2, \VS(%rsp)
	movsd 24(%\B), %xmm3
	movsd %xmm3, \WS(%rsp)
	movsd 32(%\B), %xmm4
	movsd %xmm4, \PS_(%rsp)
	movsd 40(%\B), %xmm5
	mulsd %xmm4, %xmm5
	divsd %xmm0, %xmm5
	sqrtsd %xmm5, %xmm5
	movsd %xmm5, \CS(%rsp)
	movapd %xmm1, %xmm6
	mulsd %xmm6, %xmm6
	movapd %xmm2, %xmm7
	mulsd %xmm7, %xmm7
	addsd %xmm7, %xmm6
	movapd %xmm3, %xmm7
	mulsd %xmm7, %xmm7
	addsd %xmm7, %xmm6
	mulsd %xmm0, %xmm6
	mulsd %xmm13, %xmm6
	addsd 48(%\B), %xmm6
	movsd %xmm6, \ES(%rsp)
	.endm

# CHKT OFF, BASE: if 0 < value < tiny, jump to zero-flux path
	.macro CHKT OFF, BASE
	movsd \OFF(%\BASE), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lchk\@
	comisd %xmm15, %xmm0
	jb .Lzero_face
.Lchk\@:
	.endm

# FLUXV RS, US, VS, WS, PS_, ES, UA, FA
# Writes conserved state U (into UA[0..4]) and physical flux F (into FA[0..4]).
	.macro FLUXV RS, US, VS, WS, PS_, ES, UA, FA
	movsd \RS(%rsp), %xmm0
	movsd \US(%rsp), %xmm1
	movsd \VS(%rsp), %xmm2
	movsd \WS(%rsp), %xmm3
	movsd \PS_(%rsp), %xmm4
	movsd \ES(%rsp), %xmm5
	movsd %xmm0, \UA+0(%rsp)
	movapd %xmm0, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \UA+8(%rsp)
	movapd %xmm0, %xmm7
	mulsd %xmm2, %xmm7
	movsd %xmm7, \UA+16(%rsp)
	movapd %xmm0, %xmm8
	mulsd %xmm3, %xmm8
	movsd %xmm8, \UA+24(%rsp)
	movsd %xmm5, \UA+32(%rsp)
	movsd %xmm6, \FA+0(%rsp)
	movapd %xmm6, %xmm9
	mulsd %xmm1, %xmm9
	addsd %xmm4, %xmm9
	movsd %xmm9, \FA+8(%rsp)
	movapd %xmm6, %xmm10
	mulsd %xmm2, %xmm10
	movsd %xmm10, \FA+16(%rsp)
	movapd %xmm6, %xmm11
	mulsd %xmm3, %xmm11
	movsd %xmm11, \FA+24(%rsp)
	addsd %xmm5, %xmm4
	mulsd %xmm1, %xmm4
	movsd %xmm4, \FA+32(%rsp)
	.endm

# SETK AR, AU, AV, AW, AP, AE: copy a side's scalars into the K slots
	.macro SETK AR, AU, AV, AW, AP, AE
	movsd \AR(%rsp), %xmm0
	movsd %xmm0, RHOK(%rsp)
	movsd \AU(%rsp), %xmm0
	movsd %xmm0, UK(%rsp)
	movsd \AV(%rsp), %xmm0
	movsd %xmm0, VK(%rsp)
	movsd \AW(%rsp), %xmm0
	movsd %xmm0, WK(%rsp)
	movsd \AP(%rsp), %xmm0
	movsd %xmm0, PK(%rsp)
	movsd \AE(%rsp), %xmm0
	movsd %xmm0, EK(%rsp)
	.endm

	.align 16
spark_riemann:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $FRAME, %rsp

	mov %rdi, %rbp			# n
	mov %rsi, %r13			# qm
	mov %rdx, %r12			# qp
	mov %rcx, %r14			# shock
	mov %r9, %r15			# flux
	# r8 = hybrid (kept untouched)
	movapd %xmm0, %xmm15		# tiny
	xorpd %xmm14, %xmm14		# 0.0
	movsd half(%rip), %xmm13	# 0.5
	xor %ebx, %ebx			# f = 0

.Lface_loop:
	cmp %rbp, %rbx
	jg .Ldone

	imul $56, %rbx, %r11
	lea (%r12,%r11), %rsi		# left state  = qp of cell f-1
	lea 56(%r13,%r11), %rdi		# right state = qm of cell f

	CHKT 0, rsi
	CHKT 32, rsi
	CHKT 0, rdi
	CHKT 32, rdi

	SIDE rsi, RHOL, UL, VL, WL, PL, EL, CL
	SIDE rdi, RHOR, UR, VR, WR, PR, ER, CR

	# SL = min(uL - cL, uR - cR), SR = max(uL + cL, uR + cR)
	movsd UL(%rsp), %xmm0
	subsd CL(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	subsd CR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SL(%rsp)
	movsd UL(%rsp), %xmm0
	addsd CL(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	addsd CR(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SR(%rsp)

	FLUXV RHOL, UL, VL, WL, PL, EL, ULA, FLA
	FLUXV RHOR, UR, VR, WR, PR, ER, URA, FRA

	# Choose solver: HLLE if hybrid != 0 and a neighbouring cell is shocked
	test %r8, %r8
	jz .Lhllc
	mov (%r14,%rbx,8), %rax		# shock of cell f-1
	mov 8(%r14,%rbx,8), %rdx	# shock of cell f
	or %rdx, %rax
	jnz .Lhlle

.Lhllc:
	movsd SL(%rsp), %xmm0
	comisd %xmm14, %xmm0
	jae .Luse_fl

	# qs
	movsd RHOR(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	movsd SR(%rsp), %xmm2
	movapd %xmm2, %xmm3
	subsd %xmm1, %xmm3		# SR - uR
	movapd %xmm0, %xmm4
	mulsd %xmm1, %xmm4		# rhoR*uR
	mulsd %xmm3, %xmm4		# rhoR*uR*(SR-uR)
	movapd %xmm0, %xmm6
	mulsd %xmm3, %xmm6		# rhoR*(SR-uR)
	movsd RHOL(%rsp), %xmm7
	movsd UL(%rsp), %xmm8
	movsd SL(%rsp), %xmm9
	movapd %xmm9, %xmm10
	subsd %xmm8, %xmm10		# SL - uL
	movapd %xmm7, %xmm5
	mulsd %xmm8, %xmm5		# rhoL*uL
	mulsd %xmm10, %xmm5		# rhoL*uL*(SL-uL)
	movapd %xmm7, %xmm11
	mulsd %xmm10, %xmm11		# rhoL*(SL-uL)
	subsd %xmm5, %xmm4
	addsd PL(%rsp), %xmm4
	subsd PR(%rsp), %xmm4		# numerator
	movapd %xmm6, %xmm12
	subsd %xmm11, %xmm12		# denominator
	divsd %xmm12, %xmm4		# qs in xmm4
	movsd %xmm4, QS(%rsp)

	# ps = rhoL*(SL-uL)*(qs-uL) + pL
	movapd %xmm4, %xmm0
	subsd %xmm8, %xmm0
	mulsd %xmm11, %xmm0
	addsd PL(%rsp), %xmm0
	movsd %xmm0, PS(%rsp)

	comisd %xmm14, %xmm4
	jb .Lqs_neg

	# qs >= 0: K = L, S = SL
	SETK RHOL, UL, VL, WL, PL, EL
	movsd SL(%rsp), %xmm0
	movsd %xmm0, SK(%rsp)
	lea ULA(%rsp), %r9
	lea FLA(%rsp), %r10
	jmp .Lk_done

.Lqs_neg:
	movsd SR(%rsp), %xmm0
	comisd %xmm14, %xmm0
	jb .Luse_fr
	# SR >= 0: K = R, S = SR
	SETK RHOR, UR, VR, WR, PR, ER
	movsd SR(%rsp), %xmm0
	movsd %xmm0, SK(%rsp)
	lea URA(%rsp), %r9
	lea FRA(%rsp), %r10

.Lk_done:
	# d = S - qs
	movsd SK(%rsp), %xmm0
	subsd QS(%rsp), %xmm0
	movsd %xmm0, DD(%rsp)

	# a = rhoK*(S-uK)/d
	movsd SK(%rsp), %xmm1
	subsd UK(%rsp), %xmm1		# S - uK
	movapd %xmm1, %xmm2
	mulsd RHOK(%rsp), %xmm2
	divsd DD(%rsp), %xmm2		# a
	movsd %xmm2, USA+0(%rsp)
	movapd %xmm2, %xmm3
	mulsd QS(%rsp), %xmm3
	movsd %xmm3, USA+8(%rsp)
	movapd %xmm2, %xmm3
	mulsd VK(%rsp), %xmm3
	movsd %xmm3, USA+16(%rsp)
	movapd %xmm2, %xmm3
	mulsd WK(%rsp), %xmm3
	movsd %xmm3, USA+24(%rsp)

	# Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d
	movapd %xmm1, %xmm4
	mulsd EK(%rsp), %xmm4
	divsd DD(%rsp), %xmm4
	movsd PS(%rsp), %xmm5
	mulsd QS(%rsp), %xmm5
	movsd PK(%rsp), %xmm6
	mulsd UK(%rsp), %xmm6
	subsd %xmm6, %xmm5
	divsd DD(%rsp), %xmm5
	addsd %xmm5, %xmm4
	movsd %xmm4, USA+32(%rsp)

	# F = F_K + S*(Us - U_K)
	movsd SK(%rsp), %xmm7
	xor %eax, %eax
.Lhllc_loop:
	movsd USA(%rsp,%rax,8), %xmm0
	subsd (%r9,%rax,8), %xmm0
	mulsd %xmm7, %xmm0
	addsd (%r10,%rax,8), %xmm0
	movsd %xmm0, FOA(%rsp,%rax,8)
	inc %rax
	cmp $5, %rax
	jl .Lhllc_loop
	lea FOA(%rsp), %rsi
	jmp .Lcopy_out

.Lhlle:
	movsd SL(%rsp), %xmm0
	comisd %xmm14, %xmm0
	ja .Luse_fl
	movsd SR(%rsp), %xmm1
	comisd %xmm14, %xmm1
	jb .Luse_fr
	movapd %xmm1, %xmm2
	subsd %xmm0, %xmm2		# SR - SL
	movapd %xmm1, %xmm3
	mulsd %xmm0, %xmm3		# SR*SL
	xor %eax, %eax
.Lhlle_loop:
	movsd FLA(%rsp,%rax,8), %xmm4
	mulsd %xmm1, %xmm4		# SR*F_L
	movsd FRA(%rsp,%rax,8), %xmm5
	mulsd %xmm0, %xmm5		# SL*F_R
	subsd %xmm5, %xmm4
	movsd URA(%rsp,%rax,8), %xmm6
	subsd ULA(%rsp,%rax,8), %xmm6	# U_R - U_L
	mulsd %xmm3, %xmm6
	addsd %xmm6, %xmm4
	divsd %xmm2, %xmm4
	movsd %xmm4, FOA(%rsp,%rax,8)
	inc %rax
	cmp $5, %rax
	jl .Lhlle_loop
	lea FOA(%rsp), %rsi
	jmp .Lcopy_out

.Luse_fl:
	lea FLA(%rsp), %rsi
	jmp .Lcopy_out

.Luse_fr:
	lea FRA(%rsp), %rsi
	jmp .Lcopy_out

.Lzero_face:
	movsd %xmm14, FOA+0(%rsp)
	movsd %xmm14, FOA+8(%rsp)
	movsd %xmm14, FOA+16(%rsp)
	movsd %xmm14, FOA+24(%rsp)
	movsd %xmm14, FOA+32(%rsp)
	lea FOA(%rsp), %rsi
	# fall through

.Lcopy_out:
	# copy 5 quadwords from (%rsi) to flux[5f]
	imul $40, %rbx, %rdx
	add %r15, %rdx
	xor %ecx, %ecx
.Lcp:
	mov (%rsi,%rcx,8), %rax
	mov %rax, (%rdx,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jl .Lcp
	inc %rbx
	jmp .Lface_loop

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
