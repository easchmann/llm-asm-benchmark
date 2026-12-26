	.equ	ST_UL,    0
	.equ	ST_UR,    40
	.equ	ST_FL,    80
	.equ	ST_FR,    120
	.equ	ST_US,    160
	.equ	ST_SL,    200
	.equ	ST_SR,    208
	.equ	ST_CL,    216
	.equ	ST_CR,    224
	.equ	ST_RL,    232
	.equ	ST_UXL,   240
	.equ	ST_PL,    248
	.equ	ST_RR,    256
	.equ	ST_UXR,   264
	.equ	ST_PR,    272
	.equ	ST_QS,    280
	.equ	ST_NL,    288
	.equ	ST_NR,    296
	.equ	ST_DL,    304
	.equ	ST_DR,    312
	.equ	ST_PS,    320
	.equ	ST_S,     328
	.equ	ST_SN,    336
	.equ	ST_SD,    344
	.equ	ST_SP,    352
	.equ	ST_SU,    360
	.equ	ST_SRSL,  368
	.equ	ST_DEN,   376
	.equ	ST_TINY,  384

	.text
	.p2align	4
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	subq	$400, %rsp
	movsd	%xmm0, ST_TINY(%rsp)

	# r10 = L, r11 = R, r9 = F, rdi = number of faces.
	movq	%rdx, %r10
	leaq	56(%rsi), %r11
	incq	%rdi

.Lface_loop:
	# Load the states needed repeatedly in this iteration.
	movsd	0(%r10), %xmm0
	movsd	%xmm0, ST_RL(%rsp)
	movsd	8(%r10), %xmm0
	movsd	%xmm0, ST_UXL(%rsp)
	movsd	32(%r10), %xmm0
	movsd	%xmm0, ST_PL(%rsp)

	movsd	0(%r11), %xmm0
	movsd	%xmm0, ST_RR(%rsp)
	movsd	8(%r11), %xmm0
	movsd	%xmm0, ST_UXR(%rsp)
	movsd	32(%r11), %xmm0
	movsd	%xmm0, ST_PR(%rsp)

	# Near-vacuum tests.
	movsd	ST_RL(%rsp), %xmm1
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lcheck_rr
	ucomisd	ST_TINY(%rsp), %xmm1
	jb	.Lzero_flux

.Lcheck_rr:
	movsd	ST_RR(%rsp), %xmm1
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lcheck_pl
	ucomisd	ST_TINY(%rsp), %xmm1
	jb	.Lzero_flux

.Lcheck_pl:
	movsd	ST_PL(%rsp), %xmm1
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lcheck_pr
	ucomisd	ST_TINY(%rsp), %xmm1
	jb	.Lzero_flux

.Lcheck_pr:
	movsd	ST_PR(%rsp), %xmm1
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lvacuum_done
	ucomisd	ST_TINY(%rsp), %xmm1
	jb	.Lzero_flux

.Lvacuum_done:
	# Sound speeds.
	movsd	40(%r10), %xmm0
	mulsd	ST_PL(%rsp), %xmm0
	divsd	ST_RL(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, ST_CL(%rsp)

	movsd	40(%r11), %xmm0
	mulsd	ST_PR(%rsp), %xmm0
	divsd	ST_RR(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, ST_CR(%rsp)

	# SL = min according to the source's conditional-expression semantics.
	movsd	ST_UXL(%rsp), %xmm0
	subsd	ST_CL(%rsp), %xmm0
	movsd	ST_UXR(%rsp), %xmm1
	subsd	ST_CR(%rsp), %xmm1
	movsd	%xmm1, ST_SL(%rsp)
	ucomisd	%xmm0, %xmm1
	ja	.Lsl_use_left
	jmp	.Lsl_done
.Lsl_use_left:
	movsd	%xmm0, ST_SL(%rsp)
.Lsl_done:

	# SR = max according to the source's conditional-expression semantics.
	movsd	ST_UXL(%rsp), %xmm0
	addsd	ST_CL(%rsp), %xmm0
	movsd	ST_UXR(%rsp), %xmm1
	addsd	ST_CR(%rsp), %xmm1
	movsd	%xmm1, ST_SR(%rsp)
	ucomisd	%xmm1, %xmm0
	ja	.Lsr_use_left
	jmp	.Lsr_done
.Lsr_use_left:
	movsd	%xmm0, ST_SR(%rsp)
.Lsr_done:

	# UL[0..3].
	movsd	ST_RL(%rsp), %xmm0
	movsd	%xmm0, ST_UL(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	ST_UXL(%rsp), %xmm1
	movsd	%xmm1, ST_UL+8(%rsp)
	movsd	%xmm0, %xmm2
	mulsd	16(%r10), %xmm2
	movsd	%xmm2, ST_UL+16(%rsp)
	mulsd	24(%r10), %xmm0
	movsd	%xmm0, ST_UL+24(%rsp)

	# u2L and UL[4].
	movsd	8(%r10), %xmm4
	mulsd	%xmm4, %xmm4
	movsd	16(%r10), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movsd	24(%r10), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4

	movsd	.LC_half(%rip), %xmm5
	mulsd	ST_RL(%rsp), %xmm5
	mulsd	%xmm4, %xmm5
	addsd	48(%r10), %xmm5
	movsd	%xmm5, ST_UL+32(%rsp)

	# UR[0..3].
	movsd	ST_RR(%rsp), %xmm0
	movsd	%xmm0, ST_UR(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	ST_UXR(%rsp), %xmm1
	movsd	%xmm1, ST_UR+8(%rsp)
	movsd	%xmm0, %xmm2
	mulsd	16(%r11), %xmm2
	movsd	%xmm2, ST_UR+16(%rsp)
	mulsd	24(%r11), %xmm0
	movsd	%xmm0, ST_UR+24(%rsp)

	# u2R and UR[4].
	movsd	8(%r11), %xmm4
	mulsd	%xmm4, %xmm4
	movsd	16(%r11), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movsd	24(%r11), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4

	movsd	.LC_half(%rip), %xmm5
	mulsd	ST_RR(%rsp), %xmm5
	mulsd	%xmm4, %xmm5
	addsd	48(%r11), %xmm5
	movsd	%xmm5, ST_UR+32(%rsp)

	# FL.  UL[1] and UR[1] are also FL[0] and FR[0], respectively.
	movsd	ST_UL+8(%rsp), %xmm0
	movsd	%xmm0, ST_FL(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	ST_UXL(%rsp), %xmm1
	addsd	ST_PL(%rsp), %xmm1
	movsd	%xmm1, ST_FL+8(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	16(%r10), %xmm1
	movsd	%xmm1, ST_FL+16(%rsp)
	mulsd	24(%r10), %xmm0
	movsd	%xmm0, ST_FL+24(%rsp)
	movsd	ST_UL+32(%rsp), %xmm0
	addsd	ST_PL(%rsp), %xmm0
	mulsd	ST_UXL(%rsp), %xmm0
	movsd	%xmm0, ST_FL+32(%rsp)

	# FR.
	movsd	ST_UR+8(%rsp), %xmm0
	movsd	%xmm0, ST_FR(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	ST_UXR(%rsp), %xmm1
	addsd	ST_PR(%rsp), %xmm1
	movsd	%xmm1, ST_FR+8(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	16(%r11), %xmm1
	movsd	%xmm1, ST_FR+16(%rsp)
	mulsd	24(%r11), %xmm0
	movsd	%xmm0, ST_FR+24(%rsp)
	movsd	ST_UR+32(%rsp), %xmm0
	addsd	ST_PR(%rsp), %xmm0
	mulsd	ST_UXR(%rsp), %xmm0
	movsd	%xmm0, ST_FR+32(%rsp)

	# Select the hybrid HLL path when requested and adjacent to a shock.
	testq	%r8, %r8
	je	.Lregular
	cmpq	$0, (%rcx)
	jne	.Lhybrid
	cmpq	$0, 8(%rcx)
	je	.Lregular

.Lhybrid:
	xorpd	%xmm0, %xmm0
	movsd	ST_SL(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	ja	.Lout_fl

	movsd	ST_SR(%rsp), %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lout_fr
	jmp	.Lhll

.Lregular:
	# The ordinary solver returns FL immediately when SL >= 0.
	xorpd	%xmm0, %xmm0
	movsd	ST_SL(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jae	.Lout_fl

	# nL and nR, also used in the star-state construction.
	movsd	ST_SL(%rsp), %xmm0
	subsd	ST_UXL(%rsp), %xmm0
	movsd	%xmm0, ST_NL(%rsp)
	movsd	ST_SR(%rsp), %xmm0
	subsd	ST_UXR(%rsp), %xmm0
	movsd	%xmm0, ST_NR(%rsp)

	# Contact-wave speed qs.
	movsd	ST_RR(%rsp), %xmm2
	mulsd	ST_UXR(%rsp), %xmm2
	mulsd	ST_NR(%rsp), %xmm2

	movsd	ST_RL(%rsp), %xmm3
	mulsd	ST_UXL(%rsp), %xmm3
	mulsd	ST_NL(%rsp), %xmm3

	subsd	%xmm3, %xmm2
	addsd	ST_PL(%rsp), %xmm2
	subsd	ST_PR(%rsp), %xmm2

	movsd	ST_RR(%rsp), %xmm4
	mulsd	ST_NR(%rsp), %xmm4
	movsd	ST_RL(%rsp), %xmm5
	mulsd	ST_NL(%rsp), %xmm5
	subsd	%xmm5, %xmm4

	divsd	%xmm4, %xmm2
	movsd	%xmm2, ST_QS(%rsp)

	# dL, dR, and ps.
	movsd	ST_SL(%rsp), %xmm0
	subsd	ST_QS(%rsp), %xmm0
	movsd	%xmm0, ST_DL(%rsp)
	movsd	ST_SR(%rsp), %xmm0
	subsd	ST_QS(%rsp), %xmm0
	movsd	%xmm0, ST_DR(%rsp)

	movsd	ST_RL(%rsp), %xmm0
	mulsd	ST_NL(%rsp), %xmm0
	movsd	ST_QS(%rsp), %xmm1
	subsd	ST_UXL(%rsp), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	ST_PL(%rsp), %xmm0
	movsd	%xmm0, ST_PS(%rsp)

	xorpd	%xmm0, %xmm0
	movsd	ST_QS(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jae	.Lstar_left

	movsd	ST_SR(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jae	.Lstar_right
	jmp	.Lout_fr

.Lstar_left:
	movsd	ST_SL(%rsp), %xmm0
	movsd	%xmm0, ST_S(%rsp)
	movsd	ST_NL(%rsp), %xmm0
	movsd	%xmm0, ST_SN(%rsp)
	movsd	ST_DL(%rsp), %xmm0
	movsd	%xmm0, ST_SD(%rsp)
	movsd	ST_PL(%rsp), %xmm0
	movsd	%xmm0, ST_SP(%rsp)
	movsd	ST_UXL(%rsp), %xmm0
	movsd	%xmm0, ST_SU(%rsp)
	leaq	ST_UL(%rsp), %rax
	leaq	ST_FL(%rsp), %rdx
	jmp	.Lbuild_star

.Lstar_right:
	movsd	ST_SR(%rsp), %xmm0
	movsd	%xmm0, ST_S(%rsp)
	movsd	ST_NR(%rsp), %xmm0
	movsd	%xmm0, ST_SN(%rsp)
	movsd	ST_DR(%rsp), %xmm0
	movsd	%xmm0, ST_SD(%rsp)
	movsd	ST_PR(%rsp), %xmm0
	movsd	%xmm0, ST_SP(%rsp)
	movsd	ST_UXR(%rsp), %xmm0
	movsd	%xmm0, ST_SU(%rsp)
	leaq	ST_UR(%rsp), %rax
	leaq	ST_FR(%rsp), %rdx

.Lbuild_star:
	# rax = U, rdx = FF.  SN/SD are the selected n and d.
	movsd	0(%rax), %xmm0
	mulsd	ST_SN(%rsp), %xmm0
	divsd	ST_SD(%rsp), %xmm0
	movsd	%xmm0, ST_US(%rsp)
	mulsd	ST_QS(%rsp), %xmm0
	movsd	%xmm0, ST_US+8(%rsp)

	movsd	16(%rax), %xmm0
	mulsd	ST_SN(%rsp), %xmm0
	divsd	ST_SD(%rsp), %xmm0
	movsd	%xmm0, ST_US+16(%rsp)

	movsd	24(%rax), %xmm0
	mulsd	ST_SN(%rsp), %xmm0
	divsd	ST_SD(%rsp), %xmm0
	movsd	%xmm0, ST_US+24(%rsp)

	movsd	32(%rax), %xmm0
	mulsd	ST_SN(%rsp), %xmm0
	divsd	ST_SD(%rsp), %xmm0

	movsd	ST_PS(%rsp), %xmm1
	mulsd	ST_QS(%rsp), %xmm1
	movsd	ST_SP(%rsp), %xmm2
	mulsd	ST_SU(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	divsd	ST_SD(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, ST_US+32(%rsp)

	# F[v] = FF[v] + S * (US[v] - U[v]).
	xorl	%esi, %esi
.Lstar_flux_loop:
	movsd	(%rdx,%rsi,8), %xmm0
	movsd	ST_US(%rsp,%rsi,8), %xmm1
	subsd	(%rax,%rsi,8), %xmm1
	mulsd	ST_S(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r9,%rsi,8)
	incq	%rsi
	cmpq	$5, %rsi
	jne	.Lstar_flux_loop
	jmp	.Lnext_face

.Lhll:
	movsd	ST_SR(%rsp), %xmm0
	mulsd	ST_SL(%rsp), %xmm0
	movsd	%xmm0, ST_SRSL(%rsp)
	movsd	ST_SR(%rsp), %xmm0
	subsd	ST_SL(%rsp), %xmm0
	movsd	%xmm0, ST_DEN(%rsp)

	xorl	%esi, %esi
.Lhll_loop:
	movsd	ST_SR(%rsp), %xmm0
	mulsd	ST_FL(%rsp,%rsi,8), %xmm0
	movsd	ST_SL(%rsp), %xmm1
	mulsd	ST_FR(%rsp,%rsi,8), %xmm1
	subsd	%xmm1, %xmm0

	movsd	ST_UR(%rsp,%rsi,8), %xmm1
	subsd	ST_UL(%rsp,%rsi,8), %xmm1
	mulsd	ST_SRSL(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	ST_DEN(%rsp), %xmm0
	movsd	%xmm0, (%r9,%rsi,8)

	incq	%rsi
	cmpq	$5, %rsi
	jne	.Lhll_loop
	jmp	.Lnext_face

.Lout_fl:
	leaq	ST_FL(%rsp), %rax
	jmp	.Lcopy_five
.Lout_fr:
	leaq	ST_FR(%rsp), %rax
.Lcopy_five:
	xorl	%esi, %esi
.Lcopy_five_loop:
	movsd	(%rax,%rsi,8), %xmm0
	movsd	%xmm0, (%r9,%rsi,8)
	incq	%rsi
	cmpq	$5, %rsi
	jne	.Lcopy_five_loop
	jmp	.Lnext_face

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r9)
	movsd	%xmm0, 8(%r9)
	movsd	%xmm0, 16(%r9)
	movsd	%xmm0, 24(%r9)
	movsd	%xmm0, 32(%r9)

.Lnext_face:
	addq	$56, %r10
	addq	$56, %r11
	addq	$40, %r9
	addq	$8, %rcx
	decq	%rdi
	jne	.Lface_loop

	addq	$400, %rsp
	ret
	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.p2align	3
.LC_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
