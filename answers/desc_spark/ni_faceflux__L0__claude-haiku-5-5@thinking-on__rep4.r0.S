# ni_faceflux: WENO-style reconstruction + HLL/HLLC Riemann fluxes + artificial viscosity.
# GNU as, AT&T syntax, x86-64 SysV. Scalar SSE2 only; no calls to other functions.

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# ---- stack frame layout (byte offsets from rsp) ----
	.equ F_PREVP, 0          # prevp[7]
	.equ F_QM, 56            # qm[7]
	.equ F_QP, 112           # qp[7]
	.equ F_UL, 168           # ul[5]
	.equ F_UR, 208           # ur[5]
	.equ F_FL, 248           # fl[5]
	.equ F_FR, 288           # fr[5]
	.equ F_US, 328           # us[5]
	.equ F_UA, 368           # ua[5]
	.equ F_UB, 408           # ub[5]
	.equ F_FS, 448           # scratch flux for a/b phys
	.equ F_SRCP, 488         # 4 source pointers
	.equ F_DSTU, 520         # 4 conservative dest pointers
	.equ F_DSTF, 552         # 4 flux dest pointers
	.equ F_SCR0, 584
	.equ F_SCR1, 592
	.equ F_SCR2, 600
	.equ F_SCR3, 608
	.equ F_SCR4, 616
	.equ F_SCR5, 624
	.equ F_SCR6, 632
	.equ F_FLAT, 640
	.equ F_ONEMF, 648
	.equ F_TINY, 656
	.equ F_SMDENS, 664
	.equ F_SMPRES, 672
	.equ F_CVISC, 680
	.equ F_SL, 688
	.equ F_SR, 696
	.equ F_LM, 704
	.equ F_RM, 712
	.equ F_CONTACT, 720
	.equ F_PSTAR, 728
	.equ F_FPTR, 736
	.equ F_HLLF, 744
	.equ F_CELLP, 752
	.equ F_SRSL, 760
	.equ F_SRMSL, 768
	.equ FRAME, 776

ni_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movq	%rdi, %r12                  # n
	movq	%rsi, %r13                  # q
	movq	%rdx, %r14                  # shock
	movq	%rcx, %rbx                  # hybrid
	movq	%r8, %r15                   # flux
	movsd	%xmm0, F_TINY(%rsp)
	movsd	%xmm1, F_SMDENS(%rsp)
	movsd	%xmm2, F_SMPRES(%rsp)
	movsd	%xmm3, F_CVISC(%rsp)

	movq	$-1, %rbp                   # c = -1

.Lcell_loop:
	# rax = &Q(c,0) = q + 56*(c+3)
	leaq	3(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	%r13, %rax
	movq	%rax, F_CELLP(%rsp)

	# ---------------- flattening(q, c) ----------------
	movsd	88(%rax), %xmm0             # P(c+1)
	subsd	-24(%rax), %xmm0            # - P(c-1)
	andpd	K_ABS(%rip), %xmm0          # dp
	movsd	144(%rax), %xmm1            # P(c+2)
	subsd	-80(%rax), %xmm1            # - P(c-2)
	andpd	K_ABS(%rip), %xmm1          # dp2
	maxsd	K_99(%rip), %xmm1           # dp2 > 1e-99 ? dp2 : 1e-99
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2                # b
	movsd	40(%rax), %xmm3             # gamc(c)
	mulsd	32(%rax), %xmm3             # * P(c)
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4                # z
	movsd	K_085(%rip), %xmm5
	subsd	%xmm2, %xmm5                # 0.85 - b
	divsd	K_01(%rip), %xmm5           # / 0.10
	minsd	K_ONE(%rip), %xmm5          # a = min(a,1)
	maxsd	K_ZERO(%rip), %xmm5         # a = max(a,0)
	movsd	K_ONE(%rip), %xmm6          # f = 1
	movsd	64(%rax), %xmm7             # velx(c+1)
	movsd	8(%rax), %xmm8              # velx(c)
	comisd	%xmm7, %xmm8                # ja <=> velx(c+1) < velx(c)
	jbe	.Lflat_done
	movsd	K_075(%rip), %xmm9
	subsd	%xmm4, %xmm9                # 0.75 - z
	divsd	K_05(%rip), %xmm9           # fz
	minsd	K_ONE(%rip), %xmm9          # fz = min(fz,1)
	maxsd	%xmm9, %xmm5                # a > fz ? a : fz
	movapd	%xmm5, %xmm6
.Lflat_done:
	minsd	K_ONE(%rip), %xmm6          # f = min(f,1)
	movsd	%xmm6, F_FLAT(%rsp)
	movsd	K_ONE(%rip), %xmm0
	subsd	%xmm6, %xmm0
	movsd	%xmm0, F_ONEMF(%rsp)        # 1 - f

	# ---------------- reconstruct(q, c, f) ----------------
	movq	F_CELLP(%rsp), %rax
	xorq	%r9, %r9                    # v = 0..6
.Lrec_loop:
	movsd	-112(%rax,%r9,8), %xmm0     # s0
	movsd	-56(%rax,%r9,8), %xmm1      # s1
	movsd	(%rax,%r9,8), %xmm2         # s2
	movsd	56(%rax,%r9,8), %xmm3       # s3
	movsd	112(%rax,%r9,8), %xmm4      # s4

	# cp1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd	K_2(%rip), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	K_7(%rip), %xmm6
	mulsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	movsd	K_11(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K_6(%rip), %xmm5
	movsd	%xmm5, F_SCR0(%rsp)
	# cp2 = (-s1 + 5*s2 + 2*s3)/6
	movsd	K_5(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	subsd	%xmm1, %xmm5
	movsd	K_2(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K_6(%rip), %xmm5
	movsd	%xmm5, F_SCR1(%rsp)
	# cp3 = (2*s2 + 5*s3 - s4)/6
	movsd	K_2(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	K_5(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	K_6(%rip), %xmm5
	movsd	%xmm5, F_SCR2(%rsp)
	# cm1 = (-s0 + 5*s1 + 2*s2)/6
	movsd	K_5(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm0, %xmm5
	movsd	K_2(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K_6(%rip), %xmm5
	movsd	%xmm5, F_SCR3(%rsp)
	# cm2 = (2*s1 + 5*s2 - s3)/6
	movsd	K_2(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	K_5(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	K_6(%rip), %xmm5
	movsd	%xmm5, F_SCR4(%rsp)
	# cm3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	K_11(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	K_7(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	subsd	%xmm6, %xmm5
	movsd	K_2(%rip), %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K_6(%rip), %xmm5
	movsd	%xmm5, F_SCR5(%rsp)

	# smoothness indicators: b1 -> xmm5, b2 -> xmm8, b3 -> xmm10
	# b1
	movsd	K_2(%rip), %xmm6
	mulsd	%xmm1, %xmm6                # 2*s1
	movapd	%xmm0, %xmm5
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5                # t1
	movsd	K_4(%rip), %xmm6
	mulsd	%xmm1, %xmm6                # 4*s1
	movapd	%xmm0, %xmm7
	subsd	%xmm6, %xmm7
	movsd	K_3(%rip), %xmm6
	mulsd	%xmm2, %xmm6                # 3*s2
	addsd	%xmm6, %xmm7                # u1
	mulsd	%xmm5, %xmm5
	mulsd	K_1312(%rip), %xmm5
	mulsd	%xmm7, %xmm7
	mulsd	K_025(%rip), %xmm7
	addsd	%xmm7, %xmm5                # b1
	# b2
	movsd	K_2(%rip), %xmm6
	mulsd	%xmm2, %xmm6                # 2*s2
	movapd	%xmm1, %xmm8
	subsd	%xmm6, %xmm8
	addsd	%xmm3, %xmm8                # t2
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9                # u2 = s1 - s3
	mulsd	%xmm8, %xmm8
	mulsd	K_1312(%rip), %xmm8
	mulsd	%xmm9, %xmm9
	mulsd	K_025(%rip), %xmm9
	addsd	%xmm9, %xmm8                # b2
	# b3
	movsd	K_2(%rip), %xmm6
	mulsd	%xmm3, %xmm6                # 2*s3
	movapd	%xmm2, %xmm10
	subsd	%xmm6, %xmm10
	addsd	%xmm4, %xmm10               # t3
	movsd	K_3(%rip), %xmm6
	mulsd	%xmm2, %xmm6                # 3*s2
	movsd	K_4(%rip), %xmm11
	mulsd	%xmm3, %xmm11               # 4*s3
	subsd	%xmm11, %xmm6
	addsd	%xmm4, %xmm6                # u3
	mulsd	%xmm10, %xmm10
	mulsd	K_1312(%rip), %xmm10
	mulsd	%xmm6, %xmm6
	mulsd	K_025(%rip), %xmm6
	addsd	%xmm6, %xmm10               # b3
	# tau = |b1 - b3|
	movapd	%xmm5, %xmm6
	subsd	%xmm10, %xmm6
	andpd	K_ABS(%rip), %xmm6
	# B1 -> xmm12, B2 -> xmm13, B3 -> xmm14
	movapd	%xmm5, %xmm11
	addsd	K_36(%rip), %xmm11
	movapd	%xmm6, %xmm12
	divsd	%xmm11, %xmm12
	addsd	K_ONE(%rip), %xmm12
	movapd	%xmm8, %xmm11
	addsd	K_36(%rip), %xmm11
	movapd	%xmm6, %xmm13
	divsd	%xmm11, %xmm13
	addsd	K_ONE(%rip), %xmm13
	movapd	%xmm10, %xmm11
	addsd	K_36(%rip), %xmm11
	movapd	%xmm6, %xmm14
	divsd	%xmm11, %xmm14
	addsd	K_ONE(%rip), %xmm14

	# up = (0.1*B1,0.6*B2,0.3*B3) weighted with cp1..cp3
	movsd	K_01(%rip), %xmm11
	mulsd	%xmm12, %xmm11              # w1
	movsd	K_06(%rip), %xmm7
	mulsd	%xmm13, %xmm7               # w2
	movsd	K_03(%rip), %xmm9
	mulsd	%xmm14, %xmm9               # w3
	movapd	%xmm11, %xmm15
	addsd	%xmm7, %xmm15
	addsd	%xmm9, %xmm15               # sum
	movapd	%xmm11, %xmm5
	divsd	%xmm15, %xmm5
	mulsd	F_SCR0(%rsp), %xmm5
	movapd	%xmm7, %xmm8
	divsd	%xmm15, %xmm8
	mulsd	F_SCR1(%rsp), %xmm8
	movapd	%xmm9, %xmm10
	divsd	%xmm15, %xmm10
	mulsd	F_SCR2(%rsp), %xmm10
	addsd	%xmm8, %xmm5
	addsd	%xmm10, %xmm5               # up
	movsd	%xmm5, F_SCR6(%rsp)

	# um = (0.3*B1,0.6*B2,0.1*B3) weighted with cm1..cm3
	movsd	K_03(%rip), %xmm11
	mulsd	%xmm12, %xmm11              # w1
	movsd	K_06(%rip), %xmm7
	mulsd	%xmm13, %xmm7               # w2
	movsd	K_01(%rip), %xmm9
	mulsd	%xmm14, %xmm9               # w3
	movapd	%xmm11, %xmm15
	addsd	%xmm7, %xmm15
	addsd	%xmm9, %xmm15               # sum
	movapd	%xmm11, %xmm5
	divsd	%xmm15, %xmm5
	mulsd	F_SCR3(%rsp), %xmm5
	movapd	%xmm7, %xmm8
	divsd	%xmm15, %xmm8
	mulsd	F_SCR4(%rsp), %xmm8
	movapd	%xmm9, %xmm10
	divsd	%xmm15, %xmm10
	mulsd	F_SCR5(%rsp), %xmm10
	addsd	%xmm8, %xmm5
	addsd	%xmm10, %xmm5               # um

	# flattening blend
	movsd	F_FLAT(%rsp), %xmm7
	movsd	F_ONEMF(%rsp), %xmm9
	mulsd	%xmm7, %xmm5                # f*um
	movapd	%xmm9, %xmm11
	mulsd	%xmm2, %xmm11               # (1-f)*s2
	addsd	%xmm11, %xmm5               # um
	movsd	F_SCR6(%rsp), %xmm8
	mulsd	%xmm7, %xmm8                # f*up
	movapd	%xmm9, %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm8               # up

	# monotonicity: if ((up-s2)*(s2-um) <= 0) um = up = s2
	movapd	%xmm8, %xmm9
	subsd	%xmm2, %xmm9                # up - s2
	movapd	%xmm2, %xmm10
	subsd	%xmm5, %xmm10               # s2 - um
	mulsd	%xmm10, %xmm9
	xorpd	%xmm10, %xmm10
	comisd	%xmm10, %xmm9
	jp	.Lmono_skip
	ja	.Lmono_skip
	movapd	%xmm2, %xmm5
	movapd	%xmm2, %xmm8
.Lmono_skip:
	movsd	%xmm5, F_QM(%rsp,%r9,8)
	movsd	%xmm8, F_QP(%rsp,%r9,8)
	incq	%r9
	cmpq	$7, %r9
	jl	.Lrec_loop

	# density / pressure floors
	movsd	F_SMDENS(%rsp), %xmm1
	movsd	F_QM+0(%rsp), %xmm0
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, F_QM+0(%rsp)
	movsd	F_SMDENS(%rsp), %xmm1
	movsd	F_QP+0(%rsp), %xmm0
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, F_QP+0(%rsp)
	movsd	F_SMPRES(%rsp), %xmm1
	movsd	F_QM+32(%rsp), %xmm0
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, F_QM+32(%rsp)
	movsd	F_SMPRES(%rsp), %xmm1
	movsd	F_QP+32(%rsp), %xmm0
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, F_QP+32(%rsp)

	# ---------------- riemann + viscosity for faces c >= 0 ----------------
	cmpq	$0, %rbp
	jl	.Lcopy_prev

	# F = flux + 5*c
	movq	%rbp, %rax
	imulq	$40, %rax, %rax
	addq	%r15, %rax
	movq	%rax, F_FPTR(%rsp)

	# hll = hybrid && (shock[c] || shock[c+1])
	movq	$0, F_HLLF(%rsp)
	testq	%rbx, %rbx
	jz	.Lhll_set_no
	cmpq	$0, (%r14,%rbp,8)
	jne	.Lhll_set_yes
	cmpq	$0, 8(%r14,%rbp,8)
	je	.Lhll_set_no
.Lhll_set_yes:
	movq	$1, F_HLLF(%rsp)
.Lhll_set_no:

	# cons/phys for L(prevp), R(qm), a(c-1), b(c)
	movq	%rsp, %rax
	movq	%rax, F_SRCP+0(%rsp)
	leaq	F_QM(%rsp), %rax
	movq	%rax, F_SRCP+8(%rsp)
	movq	F_CELLP(%rsp), %rax
	subq	$56, %rax
	movq	%rax, F_SRCP+16(%rsp)
	movq	F_CELLP(%rsp), %rax
	movq	%rax, F_SRCP+24(%rsp)
	leaq	F_UL(%rsp), %rax
	movq	%rax, F_DSTU+0(%rsp)
	leaq	F_UR(%rsp), %rax
	movq	%rax, F_DSTU+8(%rsp)
	leaq	F_UA(%rsp), %rax
	movq	%rax, F_DSTU+16(%rsp)
	leaq	F_UB(%rsp), %rax
	movq	%rax, F_DSTU+24(%rsp)
	leaq	F_FL(%rsp), %rax
	movq	%rax, F_DSTF+0(%rsp)
	leaq	F_FR(%rsp), %rax
	movq	%rax, F_DSTF+8(%rsp)
	leaq	F_FS(%rsp), %rax
	movq	%rax, F_DSTF+16(%rsp)
	movq	%rax, F_DSTF+24(%rsp)

	xorq	%r11, %r11
.Lcons_loop:
	movq	F_SRCP(%rsp,%r11,8), %rsi
	movq	F_DSTU(%rsp,%r11,8), %rdi
	movq	F_DSTF(%rsp,%r11,8), %r10
	movsd	0(%rsi), %xmm0             # d
	movsd	8(%rsi), %xmm1             # ux
	movsd	16(%rsi), %xmm2            # uy
	movsd	24(%rsi), %xmm3            # uz
	movsd	32(%rsi), %xmm4            # p
	movsd	48(%rsi), %xmm5            # rhoe
	movsd	%xmm0, 0(%rdi)             # u0 = d
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 8(%rdi)             # u1 = d*ux
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, 16(%rdi)            # u2 = d*uy
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, 24(%rdi)            # u3 = d*uz
	movapd	%xmm1, %xmm6
	mulsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6               # sum of squares
	movsd	K_05(%rip), %xmm7
	mulsd	%xmm0, %xmm7               # 0.5*d
	mulsd	%xmm6, %xmm7
	addsd	%xmm5, %xmm7               # + rhoe
	movsd	%xmm7, 32(%rdi)            # u4
	# phys
	movsd	0(%rdi), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 0(%r10)
	movsd	8(%rdi), %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, 8(%r10)
	movsd	16(%rdi), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 16(%r10)
	movsd	24(%rdi), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 24(%r10)
	movsd	32(%rdi), %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 32(%r10)
	incq	%r11
	cmpq	$4, %r11
	jl	.Lcons_loop

	# m = min(L.D, R.D, L.P, R.P); if (m < tiny) F = 0
	movsd	0(%rsp), %xmm0
	minsd	56(%rsp), %xmm0
	minsd	32(%rsp), %xmm0
	minsd	88(%rsp), %xmm0
	movsd	F_TINY(%rsp), %xmm1
	comisd	%xmm0, %xmm1
	ja	.Lzero_flux

	# al = sqrt(L.gamc*L.p/L.d), ar = sqrt(R.gamc*R.p/R.d)
	movsd	40(%rsp), %xmm0
	mulsd	32(%rsp), %xmm0
	divsd	0(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	96(%rsp), %xmm1
	mulsd	88(%rsp), %xmm1
	divsd	56(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1
	# sl = min(Lu-al, Ru-ar)
	movsd	8(%rsp), %xmm2
	subsd	%xmm0, %xmm2
	movsd	64(%rsp), %xmm3
	subsd	%xmm1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	%xmm2, F_SL(%rsp)
	# sr = max(Lu+al, Ru+ar)
	movsd	8(%rsp), %xmm2
	addsd	%xmm0, %xmm2
	movsd	64(%rsp), %xmm3
	addsd	%xmm1, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm2, F_SR(%rsp)

	cmpq	$0, F_HLLF(%rsp)
	jne	.Lhll

	# ---------------- HLLC ----------------
	movsd	F_SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_fl                  # sl >= 0
	movsd	F_SR(%rsp), %xmm0
	comisd	%xmm0, %xmm1
	ja	.Lcopy_fr                  # sr < 0

	# lm = L.D*(sl - L.ux)
	movsd	F_SL(%rsp), %xmm0
	subsd	8(%rsp), %xmm0
	mulsd	0(%rsp), %xmm0
	movsd	%xmm0, F_LM(%rsp)
	# rm = R.D*(sr - R.ux)
	movsd	F_SR(%rsp), %xmm0
	subsd	64(%rsp), %xmm0
	mulsd	56(%rsp), %xmm0
	movsd	%xmm0, F_RM(%rsp)
	# contact = (rm*R.ux - lm*L.ux + L.p - R.p)/(rm - lm)
	movsd	F_RM(%rsp), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	F_LM(%rsp), %xmm1
	mulsd	8(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	32(%rsp), %xmm0
	subsd	88(%rsp), %xmm0
	movsd	F_RM(%rsp), %xmm1
	subsd	F_LM(%rsp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, F_CONTACT(%rsp)
	# pstar = lm*(contact - L.ux) + L.p
	movsd	F_CONTACT(%rsp), %xmm0
	subsd	8(%rsp), %xmm0
	mulsd	F_LM(%rsp), %xmm0
	addsd	32(%rsp), %xmm0
	movsd	%xmm0, F_PSTAR(%rsp)
	# side selection
	movsd	F_CONTACT(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lside_L
	# contact < 0: right star state
	movsd	F_SR(%rsp), %xmm15
	leaq	56(%rsp), %rsi
	leaq	F_UR(%rsp), %rdi
	leaq	F_FR(%rsp), %r8
	jmp	.Lstar_common
.Lside_L:
	movsd	F_SL(%rsp), %xmm15
	movq	%rsp, %rsi
	leaq	F_UL(%rsp), %rdi
	leaq	F_FL(%rsp), %r8
	jmp	.Lstar_common

# ---------------- HLL ----------------
.Lhll:
	movsd	F_SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_fl                  # sl > 0
	movsd	F_SR(%rsp), %xmm0
	comisd	%xmm0, %xmm1
	ja	.Lcopy_fr                  # sr < 0
	movsd	F_SR(%rsp), %xmm0
	mulsd	F_SL(%rsp), %xmm0
	movsd	%xmm0, F_SRSL(%rsp)        # sr*sl
	movsd	F_SR(%rsp), %xmm0
	subsd	F_SL(%rsp), %xmm0
	movsd	%xmm0, F_SRMSL(%rsp)       # sr - sl
	movq	F_FPTR(%rsp), %r10
	xorq	%r11, %r11
.Lhll_loop:
	movsd	F_SR(%rsp), %xmm0
	mulsd	F_FL(%rsp,%r11,8), %xmm0   # sr*fl
	movsd	F_SL(%rsp), %xmm1
	mulsd	F_FR(%rsp,%r11,8), %xmm1   # sl*fr
	subsd	%xmm1, %xmm0
	movsd	F_UR(%rsp,%r11,8), %xmm2
	subsd	F_UL(%rsp,%r11,8), %xmm2   # ur - ul
	mulsd	F_SRSL(%rsp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	F_SRMSL(%rsp), %xmm0
	movsd	%xmm0, (%r10,%r11,8)
	incq	%r11
	cmpq	$5, %r11
	jl	.Lhll_loop
	jmp	.Lriem_visc

# ---------------- copy helpers ----------------
.Lcopy_fl:
	leaq	F_FL(%rsp), %rsi
	jmp	.Lcopy_common
.Lcopy_fr:
	leaq	F_FR(%rsp), %rsi
.Lcopy_common:
	movq	F_FPTR(%rsp), %rdi
	xorq	%r11, %r11
.Lcopy_loop:
	movsd	(%rsi,%r11,8), %xmm0
	movsd	%xmm0, (%rdi,%r11,8)
	incq	%r11
	cmpq	$5, %r11
	jl	.Lcopy_loop
	jmp	.Lriem_visc

.Lzero_flux:
	movq	F_FPTR(%rsp), %rdi
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rdi)
	movsd	%xmm0, 8(%rdi)
	movsd	%xmm0, 16(%rdi)
	movsd	%xmm0, 24(%rdi)
	movsd	%xmm0, 32(%rdi)
	jmp	.Lriem_visc

# ---------------- star state flux (HLLC, common to both sides) ----------------
# rsi = prim of side, rdi = cons of side, r8 = flux of side, xmm15 = bound
.Lstar_common:
	movapd	%xmm15, %xmm0
	subsd	8(%rsi), %xmm0              # numer = bound - un
	movapd	%xmm15, %xmm1
	subsd	F_CONTACT(%rsp), %xmm1      # denom = bound - contact
	# us0 = q.d*numer/denom
	movsd	0(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, F_US+0(%rsp)
	# us2 = u2*numer/denom
	movsd	16(%rdi), %xmm2
	mulsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, F_US+16(%rsp)
	# us3 = u3*numer/denom
	movsd	24(%rdi), %xmm2
	mulsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, F_US+24(%rsp)
	# us1 = us0*contact
	movsd	F_US+0(%rsp), %xmm2
	mulsd	F_CONTACT(%rsp), %xmm2
	movsd	%xmm2, F_US+8(%rsp)
	# us4 = (u4*numer + pstar*contact - q.p*un)/denom
	movsd	32(%rdi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	F_PSTAR(%rsp), %xmm3
	mulsd	F_CONTACT(%rsp), %xmm3
	addsd	%xmm3, %xmm2
	movsd	32(%rsi), %xmm3
	mulsd	8(%rsi), %xmm3
	subsd	%xmm3, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, F_US+32(%rsp)

	# F[v] = f[v] + bound*(us[v] - u[v])
	movq	F_FPTR(%rsp), %rdx
	xorq	%r11, %r11
.Lstar_loop:
	movsd	F_US(%rsp,%r11,8), %xmm0
	subsd	(%rdi,%r11,8), %xmm0
	mulsd	%xmm15, %xmm0
	addsd	(%r8,%r11,8), %xmm0
	movsd	%xmm0, (%rdx,%r11,8)
	incq	%r11
	cmpq	$5, %r11
	jl	.Lstar_loop
	jmp	.Lriem_visc

# ---------------- artificial viscosity ----------------
.Lriem_visc:
	movsd	F_CVISC(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	je	.Lvisc_skip                 # cvisc == 0
	movq	F_CELLP(%rsp), %rax
	movsd	-48(%rax), %xmm2            # a.ux = velx(c-1)
	subsd	8(%rax), %xmm2              # d = a.ux - b.ux
	xorpd	%xmm3, %xmm3
	maxsd	%xmm3, %xmm2                # d > 0 ? d : 0
	mulsd	F_CVISC(%rsp), %xmm2        # nu
	movq	F_FPTR(%rsp), %rdx
	xorq	%r11, %r11
.Lvisc_loop:
	movsd	F_UA(%rsp,%r11,8), %xmm0
	subsd	F_UB(%rsp,%r11,8), %xmm0
	mulsd	%xmm2, %xmm0
	addsd	(%rdx,%r11,8), %xmm0
	movsd	%xmm0, (%rdx,%r11,8)
	incq	%r11
	cmpq	$5, %r11
	jl	.Lvisc_loop
.Lvisc_skip:

# ---------------- prevp = qp ----------------
.Lcopy_prev:
	xorq	%r11, %r11
.Lcopy_prev_loop:
	movsd	F_QP(%rsp,%r11,8), %xmm0
	movsd	%xmm0, F_PREVP(%rsp,%r11,8)
	incq	%r11
	cmpq	$7, %r11
	jl	.Lcopy_prev_loop

	incq	%rbp
	cmpq	%r12, %rbp
	jle	.Lcell_loop

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	ni_faceflux, .-ni_faceflux

# ---------------- constants ----------------
	.section .rodata
	.p2align 4
K_ABS:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
K_ONE:	.double 1.0
K_ZERO:	.double 0.0
K_99:	.double 1e-99
K_36:	.double 1e-36
K_2:	.double 2.0
K_3:	.double 3.0
K_4:	.double 4.0
K_5:	.double 5.0
K_6:	.double 6.0
K_7:	.double 7.0
K_11:	.double 11.0
K_1312:	.quad 0x3FF1555555555555	# 13.0/12
K_025:	.double 0.25
K_01:	.double 0.1
K_06:	.double 0.6
K_03:	.double 0.3
K_085:	.double 0.85
K_075:	.double 0.75
K_05:	.double 0.5

	.section .note.GNU-stack,"",@progbits
