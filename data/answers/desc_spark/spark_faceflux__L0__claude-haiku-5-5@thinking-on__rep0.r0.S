# spark_faceflux: x86-64 GNU as (AT&T), System V ABI.
# Scalar SSE2 only, no FMA, no calls. Operation order mirrors the C source
# so results should be bit-identical in normal (non-NaN) cases.

	.section .rodata
	.p2align 4
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
K1:	.double 1.0
K2:	.double 2.0
K3:	.double 3.0
K4:	.double 4.0
K05:	.double 0.5
K025:	.double 0.25
K085:	.double 0.85
K075:	.double 0.75
K1E99:	.double 1e-99
K1E36:	.double 1e-36
K1312:	.double 1.0833333333333333	# 13/12
K01:	.double 0.1
K03:	.double 0.3
K06:	.double 0.6
K13:	.double 0.3333333333333333	# 2/6
KN16:	.double -0.16666666666666666	# -1/6
K56:	.double 0.8333333333333334	# 5/6
KN76:	.double -1.1666666666666667	# -7/6
K1156:	.double 1.8333333333333333	# 11/6

	.text

# ---- frame layout (byte offsets from rsp) ----
	.equ PREVP, 0
	.equ QM, 56
	.equ QP, 112
	.equ UL, 168
	.equ UR, 208
	.equ FL, 248
	.equ FR, 288
	.equ US, 328
	.equ S0, 368
	.equ S1, 376
	.equ S2, 384
	.equ S3, 392
	.equ S4, 400
	.equ B1, 408
	.equ B2, 416
	.equ B3, 424
	.equ UPV, 432
	.equ UMV, 440
	.equ TMP0, 448
	.equ TAU, 456
	.equ A1, 464
	.equ A2, 472
	.equ A3, 480
	.equ INV, 488
	.equ FV, 496
	.equ FDEN, 504
	.equ NN, 512
	.equ QB, 520
	.equ SH, 528
	.equ HY, 536
	.equ TINY, 544
	.equ SDEN, 552
	.equ SPRES, 560
	.equ CVISC, 568
	.equ FLUX, 576
	.equ CLS, 584
	.equ CRS, 592
	.equ SLS, 600
	.equ SRS, 608
	.equ QS, 616
	.equ PS, 624
	.equ NS, 632
	.equ DS, 640
	.equ SS, 648
	.equ HLLF, 656
	.equ HDEN, 664
	.equ SCR, 672
	.equ EA, 680
	.equ EB, 688
	.equ AVISC, 696
	.equ FRS, 704

# ---- flattening step for relative cell k (r13 = &Q(c,0), xmm8 = running min) ----
	.macro FLAT_STEP k
	movsd (56*((\k)+1)+32)(%r13), %xmm0
	subsd (56*((\k)-1)+32)(%r13), %xmm0		# dp
	movsd (56*((\k)+2)+32)(%r13), %xmm1
	subsd (56*((\k)-2)+32)(%r13), %xmm1		# dp2
	andpd ABSM(%rip), %xmm0				# ad
	andpd ABSM(%rip), %xmm1				# ad2
	movsd K1E99(%rip), %xmm2
	movapd %xmm2, %xmm3				# denom = 1e-99
	ucomisd %xmm2, %xmm1
	jbe 11f
	movapd %xmm1, %xmm3				# denom = ad2
11:
	movapd %xmm0, %xmm4
	divsd %xmm3, %xmm4				# beta
	movsd K085(%rip), %xmm5
	subsd %xmm4, %xmm5				# 0.85 - beta
	divsd FDEN(%rsp), %xmm5				# f
	ucomisd K1(%rip), %xmm5
	jb 12f
	movsd K1(%rip), %xmm5
12:
	xorpd %xmm6, %xmm6
	ucomisd %xmm6, %xmm5
	ja 13f
	xorpd %xmm5, %xmm5
13:
	movsd (56*(\k)+40)(%r13), %xmm6			# gamc
	mulsd (56*(\k)+32)(%r13), %xmm6			# gamc*p
	movapd %xmm0, %xmm7
	divsd %xmm6, %xmm7				# z
	movsd (56*((\k)+1)+8)(%r13), %xmm0		# velx(ii+1)
	ucomisd (56*((\k)-1)+8)(%r13), %xmm0		# vs velx(ii-1)
	jae 14f
	movsd K075(%rip), %xmm1
	subsd %xmm7, %xmm1				# 0.75 - z
	divsd K05(%rip), %xmm1				# fz
	ucomisd K1(%rip), %xmm1
	jb 15f
	movsd K1(%rip), %xmm1
15:
	ucomisd %xmm1, %xmm5
	ja 16f
	movapd %xmm1, %xmm5				# f = max(f, fz)
16:
	jmp 17f
14:
	movsd K1(%rip), %xmm5				# f = 1
17:
	ucomisd %xmm5, %xmm8
	jb 18f
	movapd %xmm5, %xmm8				# m = min(m, f)
18:
	.endm

# ---- sign-test helper: branch to .LRZERO if x<tiny && x>0 ----
	.macro TINYTEST off
	movsd (\off)(%rsp), %xmm0
	ucomisd TINY(%rsp), %xmm0
	jae 2f
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jbe 2f
	jmp .LRZERO
2:
	.endm

# ---- build U and F arrays for one side: pb=prim base, ub=U base, fb=F base ----
	.macro BUILD_UF pb, ub, fb
	movsd (\pb+8)(%rsp), %xmm0
	mulsd (\pb+8)(%rsp), %xmm0
	movsd (\pb+16)(%rsp), %xmm1
	mulsd (\pb+16)(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd (\pb+24)(%rsp), %xmm1
	mulsd (\pb+24)(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, SCR(%rsp)				# u2
	movsd (\pb)(%rsp), %xmm2			# rho
	movsd %xmm2, (\ub)(%rsp)
	movsd (\pb+8)(%rsp), %xmm0
	mulsd %xmm2, %xmm0
	movsd %xmm0, (\ub+8)(%rsp)
	movsd (\pb+16)(%rsp), %xmm0
	mulsd %xmm2, %xmm0
	movsd %xmm0, (\ub+16)(%rsp)
	movsd (\pb+24)(%rsp), %xmm0
	mulsd %xmm2, %xmm0
	movsd %xmm0, (\ub+24)(%rsp)
	movsd K05(%rip), %xmm0
	mulsd %xmm2, %xmm0				# 0.5*rho
	mulsd SCR(%rsp), %xmm0				# *u2
	addsd (\pb+48)(%rsp), %xmm0			# + rhoe
	movsd %xmm0, (\ub+32)(%rsp)
	movsd (\pb)(%rsp), %xmm0
	mulsd (\pb+8)(%rsp), %xmm0			# F0 = rho*u
	movsd %xmm0, (\fb)(%rsp)
	movsd %xmm0, %xmm1
	mulsd (\pb+8)(%rsp), %xmm1
	addsd (\pb+32)(%rsp), %xmm1
	movsd %xmm1, (\fb+8)(%rsp)
	movsd %xmm0, %xmm1
	mulsd (\pb+16)(%rsp), %xmm1
	movsd %xmm1, (\fb+16)(%rsp)
	movsd %xmm0, %xmm1
	mulsd (\pb+24)(%rsp), %xmm1
	movsd %xmm1, (\fb+24)(%rsp)
	movsd (\ub+32)(%rsp), %xmm1
	addsd (\pb+32)(%rsp), %xmm1
	mulsd (\pb+8)(%rsp), %xmm1
	movsd %xmm1, (\fb+32)(%rsp)
	.endm

# ---- non-hll star-state flux for one side ----
	.macro RIEM_SIDE pb, ub, fb, sslot
	movsd \sslot, %xmm0
	movsd %xmm0, SS(%rsp)
	subsd (\pb+8)(%rsp), %xmm0			# n = S - u
	movsd %xmm0, NS(%rsp)
	movsd SS(%rsp), %xmm1
	subsd QS(%rsp), %xmm1				# d = S - qs
	movsd %xmm1, DS(%rsp)
	movsd (\ub)(%rsp), %xmm0
	mulsd NS(%rsp), %xmm0
	divsd DS(%rsp), %xmm0
	movsd %xmm0, US(%rsp)				# US0
	mulsd QS(%rsp), %xmm0
	movsd %xmm0, (US+8)(%rsp)			# US1
	movsd (\ub+16)(%rsp), %xmm0
	mulsd NS(%rsp), %xmm0
	divsd DS(%rsp), %xmm0
	movsd %xmm0, (US+16)(%rsp)			# US2
	movsd (\ub+24)(%rsp), %xmm0
	mulsd NS(%rsp), %xmm0
	divsd DS(%rsp), %xmm0
	movsd %xmm0, (US+24)(%rsp)			# US3
	movsd (\ub+32)(%rsp), %xmm0
	mulsd NS(%rsp), %xmm0
	divsd DS(%rsp), %xmm0				# U4*n/d
	movsd PS(%rsp), %xmm1
	mulsd QS(%rsp), %xmm1				# ps*qs
	movsd (\pb+32)(%rsp), %xmm2
	mulsd (\pb+8)(%rsp), %xmm2			# p*u
	subsd %xmm2, %xmm1
	divsd DS(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (US+32)(%rsp)			# US4
	movsd SS(%rsp), %xmm7
	movsd US(%rsp), %xmm0
	subsd (\ub)(%rsp), %xmm0
	mulsd %xmm7, %xmm0
	addsd (\fb)(%rsp), %xmm0
	movsd %xmm0, 0(%r15)
	movsd (US+8)(%rsp), %xmm0
	subsd (\ub+8)(%rsp), %xmm0
	mulsd %xmm7, %xmm0
	addsd (\fb+8)(%rsp), %xmm0
	movsd %xmm0, 8(%r15)
	movsd (US+16)(%rsp), %xmm0
	subsd (\ub+16)(%rsp), %xmm0
	mulsd %xmm7, %xmm0
	addsd (\fb+16)(%rsp), %xmm0
	movsd %xmm0, 16(%r15)
	movsd (US+24)(%rsp), %xmm0
	subsd (\ub+24)(%rsp), %xmm0
	mulsd %xmm7, %xmm0
	addsd (\fb+24)(%rsp), %xmm0
	movsd %xmm0, 24(%r15)
	movsd (US+32)(%rsp), %xmm0
	subsd (\ub+32)(%rsp), %xmm0
	mulsd %xmm7, %xmm0
	addsd (\fb+32)(%rsp), %xmm0
	movsd %xmm0, 32(%r15)
	.endm

# ---- copy a 5-vector from frame array fb into flux (r15) ----
	.macro COPYF fb
	xorl %r14d, %r14d
101:
	movsd (\fb)(%rsp,%r14,1), %xmm0
	movsd %xmm0, (%r15,%r14,1)
	addq $8, %r14
	cmpq $40, %r14
	jb 101b
	.endm

	.globl spark_faceflux
	.type spark_faceflux, @function
spark_faceflux:
	pushq %rbx
	pushq %r13
	pushq %r14
	pushq %r15
	subq $FRS, %rsp

	movq %rdi, NN(%rsp)
	movq %rsi, QB(%rsp)
	movq %rdx, SH(%rsp)
	movq %rcx, HY(%rsp)
	movsd %xmm0, TINY(%rsp)
	movsd %xmm1, SDEN(%rsp)
	movsd %xmm2, SPRES(%rsp)
	movsd %xmm3, CVISC(%rsp)
	movq %r8, FLUX(%rsp)
	movsd K085(%rip), %xmm0
	subsd K075(%rip), %xmm0				# 0.85 - 0.75 (exact)
	movsd %xmm0, FDEN(%rsp)

	movq $-1, %rbx					# c = -1

MAINLOOP:
	cmpq NN(%rsp), %rbx
	jg DONE

	# r13 = &Q(c,0) = q + 56*c + 224
	movq %rbx, %r13
	imulq $56, %r13, %r13
	addq QB(%rsp), %r13
	addq $224, %r13

	# ---- flattening ----
	movsd K1(%rip), %xmm8
	FLAT_STEP -1
	FLAT_STEP 0
	FLAT_STEP 1
	movsd %xmm8, FV(%rsp)

	# ---- reconstruct, for v = 0..6 (r14 = 8*v) ----
	xorl %r14d, %r14d
RECV:
	movsd -112(%r13,%r14,1), %xmm0
	movsd %xmm0, S0(%rsp)
	movsd -56(%r13,%r14,1), %xmm0
	movsd %xmm0, S1(%rsp)
	movsd (%r13,%r14,1), %xmm0
	movsd %xmm0, S2(%rsp)
	movsd 56(%r13,%r14,1), %xmm0
	movsd %xmm0, S3(%rsp)
	movsd 112(%r13,%r14,1), %xmm0
	movsd %xmm0, S4(%rsp)

	# b1
	movsd S0(%rsp), %xmm0
	movsd S1(%rsp), %xmm1
	mulsd K2(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd S2(%rsp), %xmm0				# t
	movsd S0(%rsp), %xmm1
	movsd S1(%rsp), %xmm2
	mulsd K4(%rip), %xmm2
	subsd %xmm2, %xmm1
	movsd S2(%rsp), %xmm2
	mulsd K3(%rip), %xmm2
	addsd %xmm2, %xmm1				# u
	mulsd %xmm0, %xmm0
	mulsd K1312(%rip), %xmm0
	mulsd %xmm1, %xmm1
	mulsd K025(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, B1(%rsp)

	# b2
	movsd S1(%rsp), %xmm0
	movsd S2(%rsp), %xmm1
	mulsd K2(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd S3(%rsp), %xmm0				# t
	movsd S1(%rsp), %xmm1
	subsd S3(%rsp), %xmm1				# u
	mulsd %xmm0, %xmm0
	mulsd K1312(%rip), %xmm0
	mulsd %xmm1, %xmm1
	mulsd K025(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, B2(%rsp)

	# b3
	movsd S2(%rsp), %xmm0
	movsd S3(%rsp), %xmm1
	mulsd K2(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd S4(%rsp), %xmm0				# t
	movsd S2(%rsp), %xmm1
	mulsd K3(%rip), %xmm1
	movsd S3(%rsp), %xmm2
	mulsd K4(%rip), %xmm2
	subsd %xmm2, %xmm1
	addsd S4(%rsp), %xmm1				# u
	mulsd %xmm0, %xmm0
	mulsd K1312(%rip), %xmm0
	mulsd %xmm1, %xmm1
	mulsd K025(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, B3(%rsp)

	# tau = |b1 - b3|
	movsd B1(%rsp), %xmm0
	subsd B3(%rsp), %xmm0
	andpd ABSM(%rip), %xmm0
	movsd %xmm0, TAU(%rsp)

	# b1 = 1 + tau/(b1+1e-36)
	movsd B1(%rsp), %xmm1
	addsd K1E36(%rip), %xmm1
	movsd TAU(%rsp), %xmm0
	divsd %xmm1, %xmm0
	addsd K1(%rip), %xmm0
	movsd %xmm0, B1(%rsp)
	# b2
	movsd B2(%rsp), %xmm1
	addsd K1E36(%rip), %xmm1
	movsd TAU(%rsp), %xmm0
	divsd %xmm1, %xmm0
	addsd K1(%rip), %xmm0
	movsd %xmm0, B2(%rsp)
	# b3
	movsd B3(%rsp), %xmm1
	addsd K1E36(%rip), %xmm1
	movsd TAU(%rsp), %xmm0
	divsd %xmm1, %xmm0
	addsd K1(%rip), %xmm0
	movsd %xmm0, B3(%rsp)

	# ---- up: a = (0.1, 0.6, 0.3) * b ----
	movsd B1(%rsp), %xmm0
	mulsd K01(%rip), %xmm0
	movsd %xmm0, A1(%rsp)
	movsd B2(%rsp), %xmm1
	mulsd K06(%rip), %xmm1
	movsd %xmm1, A2(%rsp)
	movsd B3(%rsp), %xmm2
	mulsd K03(%rip), %xmm2
	movsd %xmm2, A3(%rsp)
	movsd A1(%rsp), %xmm3
	addsd A2(%rsp), %xmm3
	addsd A3(%rsp), %xmm3
	movsd K1(%rip), %xmm4
	divsd %xmm3, %xmm4
	movsd %xmm4, INV(%rsp)

	# X1 = (2/6*s0 + -7/6*s1) + 11/6*s2 ; T1 = (inv*a1)*X1
	movsd S0(%rsp), %xmm0
	mulsd K13(%rip), %xmm0
	movsd S1(%rsp), %xmm1
	mulsd KN76(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd S2(%rsp), %xmm1
	mulsd K1156(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd INV(%rsp), %xmm1
	mulsd A1(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, TMP0(%rsp)

	# X2 = (-1/6*s1 + 5/6*s2) + 2/6*s3 ; T2
	movsd S1(%rsp), %xmm0
	mulsd KN16(%rip), %xmm0
	movsd S2(%rsp), %xmm1
	mulsd K56(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd S3(%rsp), %xmm1
	mulsd K13(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd INV(%rsp), %xmm1
	mulsd A2(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	addsd TMP0(%rsp), %xmm1
	movsd %xmm1, TMP0(%rsp)

	# X3 = (2/6*s2 + 5/6*s3) + -1/6*s4 ; T3
	movsd S2(%rsp), %xmm0
	mulsd K13(%rip), %xmm0
	movsd S3(%rsp), %xmm1
	mulsd K56(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd S4(%rsp), %xmm1
	mulsd KN16(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd INV(%rsp), %xmm1
	mulsd A3(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	addsd TMP0(%rsp), %xmm1
	movsd %xmm1, UPV(%rsp)

	# up = f*up + (1-f)*s2
	movsd FV(%rsp), %xmm0
	movsd UPV(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd K1(%rip), %xmm2
	subsd %xmm0, %xmm2
	mulsd S2(%rsp), %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, UPV(%rsp)

	# ---- um: a = (0.3, 0.6, 0.1) * b ----
	movsd B1(%rsp), %xmm0
	mulsd K03(%rip), %xmm0
	movsd %xmm0, A1(%rsp)
	movsd B2(%rsp), %xmm1
	mulsd K06(%rip), %xmm1
	movsd %xmm1, A2(%rsp)
	movsd B3(%rsp), %xmm2
	mulsd K01(%rip), %xmm2
	movsd %xmm2, A3(%rsp)
	movsd A1(%rsp), %xmm3
	addsd A2(%rsp), %xmm3
	addsd A3(%rsp), %xmm3
	movsd K1(%rip), %xmm4
	divsd %xmm3, %xmm4
	movsd %xmm4, INV(%rsp)

	# Y1 = (-1/6*s0 + 5/6*s1) + 2/6*s2 ; T1
	movsd S0(%rsp), %xmm0
	mulsd KN16(%rip), %xmm0
	movsd S1(%rsp), %xmm1
	mulsd K56(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd S2(%rsp), %xmm1
	mulsd K13(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd INV(%rsp), %xmm1
	mulsd A1(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, TMP0(%rsp)

	# Y2 = (2/6*s1 + 5/6*s2) + -1/6*s3 ; T2
	movsd S1(%rsp), %xmm0
	mulsd K13(%rip), %xmm0
	movsd S2(%rsp), %xmm1
	mulsd K56(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd S3(%rsp), %xmm1
	mulsd KN16(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd INV(%rsp), %xmm1
	mulsd A2(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	addsd TMP0(%rsp), %xmm1
	movsd %xmm1, TMP0(%rsp)

	# Y3 = (11/6*s2 + -7/6*s3) + 2/6*s4 ; T3
	movsd S2(%rsp), %xmm0
	mulsd K1156(%rip), %xmm0
	movsd S3(%rsp), %xmm1
	mulsd KN76(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd S4(%rsp), %xmm1
	mulsd K13(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd INV(%rsp), %xmm1
	mulsd A3(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	addsd TMP0(%rsp), %xmm1
	movsd %xmm1, UMV(%rsp)

	# um = f*um + (1-f)*s2
	movsd FV(%rsp), %xmm0
	movsd UMV(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd K1(%rip), %xmm2
	subsd %xmm0, %xmm2
	mulsd S2(%rsp), %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, UMV(%rsp)

	# monotonicity: if ((up-s2)*(s2-um) <= 0) up = um = s2
	movsd UPV(%rsp), %xmm0
	subsd S2(%rsp), %xmm0
	movsd S2(%rsp), %xmm1
	subsd UMV(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	xorpd %xmm2, %xmm2
	ucomisd %xmm2, %xmm0
	ja .LMONO
	movsd S2(%rsp), %xmm0
	movsd %xmm0, UPV(%rsp)
	movsd %xmm0, UMV(%rsp)
.LMONO:
	movsd UPV(%rsp), %xmm0
	movsd %xmm0, QP(%rsp,%r14,1)
	movsd UMV(%rsp), %xmm0
	movsd %xmm0, QM(%rsp,%r14,1)

	addq $8, %r14
	cmpq $56, %r14
	jb RECV

	# floors
	movsd QP(%rsp), %xmm0
	ucomisd SDEN(%rsp), %xmm0
	jae .LC1
	movsd SDEN(%rsp), %xmm0
	movsd %xmm0, QP(%rsp)
.LC1:
	movsd QP+32(%rsp), %xmm0
	ucomisd SPRES(%rsp), %xmm0
	jae .LC2
	movsd SPRES(%rsp), %xmm0
	movsd %xmm0, QP+32(%rsp)
.LC2:
	movsd QM(%rsp), %xmm0
	ucomisd SDEN(%rsp), %xmm0
	jae .LC3
	movsd SDEN(%rsp), %xmm0
	movsd %xmm0, QM(%rsp)
.LC3:
	movsd QM+32(%rsp), %xmm0
	ucomisd SPRES(%rsp), %xmm0
	jae .LC4
	movsd SPRES(%rsp), %xmm0
	movsd %xmm0, QM+32(%rsp)
.LC4:

	# ---- face flux for c >= 0 ----
	testq %rbx, %rbx
	js .LPREV

	# r15 = flux + 5*c (doubles)
	movq %rbx, %r15
	imulq $40, %r15, %r15
	addq FLUX(%rsp), %r15

	# hll = hybrid && (shock[c] || shock[c+1])
	movq $0, HLLF(%rsp)
	cmpq $0, HY(%rsp)
	je .LHLLNO
	movq SH(%rsp), %rax
	cmpq $0, (%rax,%rbx,8)
	jne .LHLLYES
	cmpq $0, 8(%rax,%rbx,8)
	je .LHLLNO
.LHLLYES:
	movq $1, HLLF(%rsp)
.LHLLNO:

	# tiny checks on rL, rR, pL, pR
	TINYTEST 0
	TINYTEST 56
	TINYTEST 32
	TINYTEST 88

	# cL = sqrt(gL*pL/rL), cR = sqrt(gR*pR/rR)
	movsd 40(%rsp), %xmm0
	mulsd 32(%rsp), %xmm0
	divsd 0(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CLS(%rsp)
	movsd 96(%rsp), %xmm0
	mulsd 88(%rsp), %xmm0
	divsd 56(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CRS(%rsp)

	# SL = min(uL-cL, uR-cR)
	movsd 8(%rsp), %xmm0
	subsd CLS(%rsp), %xmm0
	movsd 64(%rsp), %xmm1
	subsd CRS(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SLS(%rsp)
	# SR = max(uL+cL, uR+cR)
	movsd 8(%rsp), %xmm0
	addsd CLS(%rsp), %xmm0
	movsd 64(%rsp), %xmm1
	addsd CRS(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SRS(%rsp)

	BUILD_UF 0, UL, FL
	BUILD_UF 56, UR, FR

	cmpq $0, HLLF(%rsp)
	je .LNONHLL

	# ---- HLL ----
	movsd SRS(%rsp), %xmm0
	subsd SLS(%rsp), %xmm0
	movsd %xmm0, HDEN(%rsp)
	xorpd %xmm1, %xmm1
	movsd SLS(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	ja .LHLLFL				# SL > 0
	movsd SRS(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .LHLLFR				# SR < 0
	xorl %r14d, %r14d
.LHLLLOOP:
	movsd FL(%rsp,%r14,1), %xmm3
	mulsd SRS(%rsp), %xmm3			# SR*FL
	movsd FR(%rsp,%r14,1), %xmm4
	mulsd SLS(%rsp), %xmm4			# SL*FR
	subsd %xmm4, %xmm3
	movsd SRS(%rsp), %xmm5
	mulsd SLS(%rsp), %xmm5			# SR*SL
	movsd UR(%rsp,%r14,1), %xmm6
	subsd UL(%rsp,%r14,1), %xmm6		# UR-UL
	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm3
	divsd HDEN(%rsp), %xmm3
	movsd %xmm3, (%r15,%r14,1)
	addq $8, %r14
	cmpq $40, %r14
	jb .LHLLLOOP
	jmp .LVISC
.LHLLFL:
	COPYF FL
	jmp .LVISC
.LHLLFR:
	COPYF FR
	jmp .LVISC

	# ---- exact Riemann (HLLC) ----
.LNONHLL:
	movsd SLS(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jae .LNHFL				# SL >= 0

	# qs = ((rR*uR*(SR-uR) - rL*uL*(SL-uL)) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
	movsd 56(%rsp), %xmm0
	mulsd 64(%rsp), %xmm0			# rR*uR
	movsd SRS(%rsp), %xmm1
	subsd 64(%rsp), %xmm1			# SR-uR
	mulsd %xmm1, %xmm0
	movsd 0(%rsp), %xmm2
	mulsd 8(%rsp), %xmm2			# rL*uL
	movsd SLS(%rsp), %xmm3
	subsd 8(%rsp), %xmm3			# SL-uL
	mulsd %xmm3, %xmm2
	subsd %xmm2, %xmm0
	addsd 32(%rsp), %xmm0			# + pL
	subsd 88(%rsp), %xmm0			# - pR
	movsd 56(%rsp), %xmm1
	movsd SRS(%rsp), %xmm4
	subsd 64(%rsp), %xmm4			# SR-uR
	mulsd %xmm4, %xmm1
	movsd 0(%rsp), %xmm5
	movsd SLS(%rsp), %xmm6
	subsd 8(%rsp), %xmm6			# SL-uL
	mulsd %xmm6, %xmm5
	subsd %xmm5, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, QS(%rsp)

	# ps = rL*nL*(qs-uL) + pL
	movsd 0(%rsp), %xmm0
	movsd SLS(%rsp), %xmm1
	subsd 8(%rsp), %xmm1			# nL = SL-uL
	mulsd %xmm1, %xmm0
	movsd QS(%rsp), %xmm2
	subsd 8(%rsp), %xmm2			# qs-uL
	mulsd %xmm2, %xmm0
	addsd 32(%rsp), %xmm0
	movsd %xmm0, PS(%rsp)

	movsd QS(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jb .LQSNEG				# qs < 0
	RIEM_SIDE 0, UL, FL, SLS(%rsp)
	jmp .LVISC
.LQSNEG:
	movsd SRS(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .LNHFR				# SR < 0
	RIEM_SIDE 56, UR, FR, SRS(%rsp)
	jmp .LVISC
.LNHFR:
	COPYF FR
	jmp .LVISC
.LNHFL:
	COPYF FL
	jmp .LVISC

	# ---- zero flux (tiny state) ----
.LRZERO:
	xorpd %xmm0, %xmm0
	xorl %r14d, %r14d
.LRZLOOP:
	movsd %xmm0, (%r15,%r14,1)
	addq $8, %r14
	cmpq $40, %r14
	jb .LRZLOOP
	jmp .LVISC

	# ---- artificial viscosity (a = Q(c-1), b = Q(c)) ----
.LVISC:
	movsd -48(%r13), %xmm0			# a.velx
	subsd 8(%r13), %xmm0			# d = ax - bx
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	ja .LVPOS
	xorpd %xmm0, %xmm0
.LVPOS:
	mulsd CVISC(%rsp), %xmm0
	movsd %xmm0, AVISC(%rsp)

	# ea = aD*0.5*(vx^2+vy^2+vz^2) + aE
	movsd -48(%r13), %xmm0
	mulsd -48(%r13), %xmm0
	movsd -40(%r13), %xmm1
	mulsd -40(%r13), %xmm1
	addsd %xmm1, %xmm0
	movsd -32(%r13), %xmm1
	mulsd -32(%r13), %xmm1
	addsd %xmm1, %xmm0
	movsd -56(%r13), %xmm1
	mulsd K05(%rip), %xmm1
	mulsd %xmm0, %xmm1
	addsd -8(%r13), %xmm1
	movsd %xmm1, EA(%rsp)

	# eb = bD*0.5*(...) + bE
	movsd 8(%r13), %xmm0
	mulsd 8(%r13), %xmm0
	movsd 16(%r13), %xmm1
	mulsd 16(%r13), %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%r13), %xmm1
	mulsd 24(%r13), %xmm1
	addsd %xmm1, %xmm0
	movsd 0(%r13), %xmm1
	mulsd K05(%rip), %xmm1
	mulsd %xmm0, %xmm1
	addsd 48(%r13), %xmm1
	movsd %xmm1, EB(%rsp)

	# F0 += avisc*(aD-bD)
	movsd -56(%r13), %xmm0
	subsd 0(%r13), %xmm0
	mulsd AVISC(%rsp), %xmm0
	addsd 0(%r15), %xmm0
	movsd %xmm0, 0(%r15)
	# F1 += avisc*(aD*aVX - bD*bVX)
	movsd -56(%r13), %xmm0
	mulsd -48(%r13), %xmm0
	movsd 0(%r13), %xmm1
	mulsd 8(%r13), %xmm1
	subsd %xmm1, %xmm0
	mulsd AVISC(%rsp), %xmm0
	addsd 8(%r15), %xmm0
	movsd %xmm0, 8(%r15)
	# F2 += avisc*(aD*aVY - bD*bVY)
	movsd -56(%r13), %xmm0
	mulsd -40(%r13), %xmm0
	movsd 0(%r13), %xmm1
	mulsd 16(%r13), %xmm1
	subsd %xmm1, %xmm0
	mulsd AVISC(%rsp), %xmm0
	addsd 16(%r15), %xmm0
	movsd %xmm0, 16(%r15)
	# F3 += avisc*(aD*aVZ - bD*bVZ)
	movsd -56(%r13), %xmm0
	mulsd -32(%r13), %xmm0
	movsd 0(%r13), %xmm1
	mulsd 24(%r13), %xmm1
	subsd %xmm1, %xmm0
	mulsd AVISC(%rsp), %xmm0
	addsd 24(%r15), %xmm0
	movsd %xmm0, 24(%r15)
	# F4 += avisc*(ea - eb)
	movsd EA(%rsp), %xmm0
	subsd EB(%rsp), %xmm0
	mulsd AVISC(%rsp), %xmm0
	addsd 32(%r15), %xmm0
	movsd %xmm0, 32(%r15)

	# ---- prevp = qp ; next cell ----
.LPREV:
	xorl %r14d, %r14d
.LPC:
	movsd QP(%rsp,%r14,1), %xmm0
	movsd %xmm0, PREVP(%rsp,%r14,1)
	addq $8, %r14
	cmpq $56, %r14
	jb .LPC
	incq %rbx
	jmp MAINLOOP

DONE:
	addq $FRS, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %rbx
	ret
	.size spark_faceflux, .-spark_faceflux

	.section .note.GNU-stack,"",@progbits
