	.text
	.globl spark_faceflux
	.type spark_faceflux, @function

# Stack frame layout (offsets from %rsp)
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#  32 Rprev[7], 88 Lcur[7], 144 Rcur[7], 200 coef
# 208 UL[5], 248 UR[5], 288 FL[5], 328 FR[5]
# 368 wmL, 376 wpL, 384 wmR, 392 wpR
# 400 S, 408 qs, 416 ps, 424 T[5], 472 SL, 480 SR

.macro FLAT k
	lea	(\k*56)(%r8), %rax
	movsd	56+32(%rax), %xmm5
	subsd	-56+32(%rax), %xmm5
	andpd	absmask(%rip), %xmm5
	movsd	112+32(%rax), %xmm6
	subsd	-112+32(%rax), %xmm6
	andpd	absmask(%rip), %xmm6
	maxsd	c1e99(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	movsd	40(%rax), %xmm6
	mulsd	32(%rax), %xmm6
	movapd	%xmm5, %xmm8
	divsd	%xmm6, %xmm8
	movsd	c085(%rip), %xmm9
	movapd	%xmm9, %xmm10
	subsd	c075(%rip), %xmm10
	subsd	%xmm7, %xmm9
	divsd	%xmm10, %xmm9
	maxsd	%xmm0, %xmm9
	minsd	%xmm1, %xmm9
	movsd	c075(%rip), %xmm11
	subsd	%xmm8, %xmm11
	divsd	half(%rip), %xmm11
	minsd	%xmm1, %xmm11
	maxsd	%xmm11, %xmm9
	movsd	56+8(%rax), %xmm12
	ucomisd	-56+8(%rax), %xmm12
	jb	2f
	movapd	%xmm1, %xmm9
2:
	minsd	%xmm9, %xmm4
.endm

.macro SIDE st, U, F, WM, WP
	movsd	\st+0(%rsp), %xmm0
	movsd	\st+8(%rsp), %xmm1
	movsd	\st+16(%rsp), %xmm2
	movsd	\st+24(%rsp), %xmm3
	movsd	\st+32(%rsp), %xmm4
	movsd	\st+40(%rsp), %xmm5
	movsd	\st+48(%rsp), %xmm6
	movapd	%xmm5, %xmm7
	mulsd	%xmm4, %xmm7
	divsd	%xmm0, %xmm7
	sqrtsd	%xmm7, %xmm7
	movapd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm8, \WM(%rsp)
	addsd	%xmm1, %xmm7
	movsd	%xmm7, \WP(%rsp)
	movapd	%xmm1, %xmm8
	mulsd	%xmm1, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm3, %xmm9
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm8
	mulsd	half(%rip), %xmm8
	mulsd	%xmm0, %xmm8
	addsd	%xmm6, %xmm8
	movsd	%xmm0, \U+0(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, \U+8(%rsp)
	movsd	%xmm9, \F+0(%rsp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, \U+16(%rsp)
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, \F+16(%rsp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, \U+24(%rsp)
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, \F+24(%rsp)
	movsd	%xmm8, \U+32(%rsp)
	movapd	%xmm9, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, \F+8(%rsp)
	movapd	%xmm8, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, \F+32(%rsp)
.endm

.macro CHKZ off
	movsd	\off(%rsp), %xmm1
	ucomisd	%xmm7, %xmm1
	jbe	1f
	ucomisd	%xmm0, %xmm1
	jb	zero_flux
1:
.endm

.macro CONSQ d, out
	movsd	\d(%r8), %xmm0
	movsd	\d+8(%r8), %xmm1
	movsd	\d+16(%r8), %xmm2
	movsd	\d+24(%r8), %xmm3
	movsd	\d+48(%r8), %xmm6
	movsd	%xmm0, \out+0(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, \out+8(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, \out+16(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, \out+24(%rsp)
	movapd	%xmm1, %xmm8
	mulsd	%xmm1, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm3, %xmm9
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	half(%rip), %xmm8
	addsd	%xmm6, %xmm8
	movsd	%xmm8, \out+32(%rsp)
.endm

spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$536, %rsp
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	movq	%rdi, %r13
	movq	%rsi, %r14
	movq	%rdx, %r15
	movq	%rcx, %rbx
	movq	%r8, %rbp
	movq	$-1, %r12

loop_top:
	leaq	4(%r12), %rax
	imulq	$56, %rax, %rax
	leaq	(%r14,%rax), %r8
	# flattening coefficient
	pxor	%xmm0, %xmm0
	movsd	one(%rip), %xmm1
	movapd	%xmm1, %xmm4
	FLAT	-1
	FLAT	0
	FLAT	1
	movsd	%xmm4, 200(%rsp)
	# reconstruction
	xorl	%ecx, %ecx
recon_loop:
	leaq	(%r8,%rcx,8), %r9
	movsd	-112(%r9), %xmm0
	movsd	-56(%r9), %xmm1
	movsd	0(%r9), %xmm2
	movsd	56(%r9), %xmm3
	movsd	112(%r9), %xmm4
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5
	movapd	%xmm5, %xmm6
	addsd	%xmm5, %xmm6
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	addsd	%xmm2, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	c1312(%rip), %xmm7
	movapd	%xmm0, %xmm8
	subsd	%xmm6, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	three(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	quarter(%rip), %xmm8
	addsd	%xmm8, %xmm7
	# b2
	movapd	%xmm2, %xmm9
	addsd	%xmm2, %xmm9
	movapd	%xmm1, %xmm8
	subsd	%xmm9, %xmm8
	addsd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	c1312(%rip), %xmm8
	movapd	%xmm1, %xmm10
	subsd	%xmm3, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	quarter(%rip), %xmm10
	addsd	%xmm10, %xmm8
	# b3
	movapd	%xmm3, %xmm10
	addsd	%xmm3, %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm4, %xmm11
	mulsd	%xmm11, %xmm11
	mulsd	c1312(%rip), %xmm11
	movapd	%xmm2, %xmm13
	mulsd	three(%rip), %xmm13
	movapd	%xmm10, %xmm14
	addsd	%xmm10, %xmm14
	subsd	%xmm14, %xmm13
	addsd	%xmm4, %xmm13
	mulsd	%xmm13, %xmm13
	mulsd	quarter(%rip), %xmm13
	addsd	%xmm13, %xmm11
	# tau
	movapd	%xmm7, %xmm12
	subsd	%xmm11, %xmm12
	andpd	absmask(%rip), %xmm12
	addsd	eps(%rip), %xmm7
	movapd	%xmm12, %xmm13
	divsd	%xmm7, %xmm13
	addsd	one(%rip), %xmm13
	addsd	eps(%rip), %xmm8
	movapd	%xmm12, %xmm14
	divsd	%xmm8, %xmm14
	addsd	one(%rip), %xmm14
	addsd	eps(%rip), %xmm11
	movapd	%xmm12, %xmm15
	divsd	%xmm11, %xmm15
	addsd	one(%rip), %xmm15
	# right face candidates
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	seven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	eleven(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	six(%rip), %xmm5
	movapd	%xmm2, %xmm6
	mulsd	five(%rip), %xmm6
	subsd	%xmm1, %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	divsd	six(%rip), %xmm6
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	five(%rip), %xmm8
	addsd	%xmm8, %xmm7
	subsd	%xmm4, %xmm7
	divsd	six(%rip), %xmm7
	movsd	c01(%rip), %xmm8
	mulsd	%xmm13, %xmm8
	movsd	c06(%rip), %xmm9
	mulsd	%xmm14, %xmm9
	movsd	c03(%rip), %xmm10
	mulsd	%xmm15, %xmm10
	movapd	%xmm8, %xmm11
	mulsd	%xmm5, %xmm11
	movapd	%xmm9, %xmm12
	mulsd	%xmm6, %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm10, %xmm12
	mulsd	%xmm7, %xmm12
	addsd	%xmm12, %xmm11
	addsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8
	divsd	%xmm8, %xmm11
	# left face
	movsd	c03(%rip), %xmm8
	mulsd	%xmm13, %xmm8
	movsd	c06(%rip), %xmm9
	mulsd	%xmm14, %xmm9
	movsd	c01(%rip), %xmm10
	mulsd	%xmm15, %xmm10
	movapd	%xmm1, %xmm5
	mulsd	five(%rip), %xmm5
	subsd	%xmm0, %xmm5
	movapd	%xmm2, %xmm13
	addsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm5
	divsd	six(%rip), %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm13
	mulsd	five(%rip), %xmm13
	addsd	%xmm13, %xmm6
	subsd	%xmm3, %xmm6
	divsd	six(%rip), %xmm6
	movapd	%xmm2, %xmm7
	mulsd	eleven(%rip), %xmm7
	movapd	%xmm3, %xmm13
	mulsd	seven(%rip), %xmm13
	subsd	%xmm13, %xmm7
	movapd	%xmm4, %xmm13
	addsd	%xmm4, %xmm13
	addsd	%xmm13, %xmm7
	divsd	six(%rip), %xmm7
	movapd	%xmm8, %xmm12
	mulsd	%xmm5, %xmm12
	movapd	%xmm9, %xmm13
	mulsd	%xmm6, %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm10, %xmm13
	mulsd	%xmm7, %xmm13
	addsd	%xmm13, %xmm12
	addsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8
	divsd	%xmm8, %xmm12
	# mix with coefficient
	movsd	200(%rsp), %xmm13
	movsd	one(%rip), %xmm14
	subsd	%xmm13, %xmm14
	mulsd	%xmm2, %xmm14
	mulsd	%xmm13, %xmm11
	addsd	%xmm14, %xmm11
	mulsd	%xmm13, %xmm12
	addsd	%xmm14, %xmm12
	# monotonicity
	movapd	%xmm11, %xmm5
	subsd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm12, %xmm6
	mulsd	%xmm6, %xmm5
	pxor	%xmm7, %xmm7
	ucomisd	%xmm5, %xmm7
	jb	keep_states
	movapd	%xmm2, %xmm11
	movapd	%xmm2, %xmm12
keep_states:
	movsd	%xmm11, 144(%rsp,%rcx,8)
	movsd	%xmm12, 88(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jb	recon_loop
	# floors
	movsd	88(%rsp), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 88(%rsp)
	movsd	144(%rsp), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 144(%rsp)
	movsd	120(%rsp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 120(%rsp)
	movsd	176(%rsp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 176(%rsp)

	testq	%r12, %r12
	js	copyR

	# ---------- Riemann solver at face r12 ----------
	movsd	0(%rsp), %xmm0
	pxor	%xmm7, %xmm7
	CHKZ	32
	CHKZ	88
	CHKZ	64
	CHKZ	120
	SIDE	32, 208, 288, 368, 376
	SIDE	88, 248, 328, 384, 392
	movsd	368(%rsp), %xmm0
	minsd	384(%rsp), %xmm0
	movsd	%xmm0, 472(%rsp)
	movsd	376(%rsp), %xmm0
	maxsd	392(%rsp), %xmm0
	movsd	%xmm0, 480(%rsp)
	testq	%rbx, %rbx
	jz	hllc
	movq	(%r15,%r12,8), %rax
	orq	8(%r15,%r12,8), %rax
	jz	hllc
	# HLL
	movsd	472(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	use_FL
	movsd	480(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	use_FR
	movsd	480(%rsp), %xmm5
	movsd	472(%rsp), %xmm6
	movapd	%xmm5, %xmm7
	mulsd	%xmm6, %xmm7
	movapd	%xmm5, %xmm8
	subsd	%xmm6, %xmm8
	xorl	%ecx, %ecx
hll_loop:
	movsd	288(%rsp,%rcx,8), %xmm2
	mulsd	%xmm5, %xmm2
	movsd	328(%rsp,%rcx,8), %xmm3
	mulsd	%xmm6, %xmm3
	movsd	248(%rsp,%rcx,8), %xmm4
	subsd	208(%rsp,%rcx,8), %xmm4
	mulsd	%xmm7, %xmm4
	subsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	divsd	%xmm8, %xmm2
	movsd	%xmm2, 424(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jb	hll_loop
	jmp	visc

hllc:
	movsd	472(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	use_FL
	movsd	480(%rsp), %xmm2
	subsd	96(%rsp), %xmm2		# SR - uR
	movsd	472(%rsp), %xmm3
	subsd	40(%rsp), %xmm3		# SL - uL
	movsd	88(%rsp), %xmm4
	mulsd	96(%rsp), %xmm4
	mulsd	%xmm2, %xmm4
	movsd	32(%rsp), %xmm5
	mulsd	40(%rsp), %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4
	addsd	64(%rsp), %xmm4
	subsd	120(%rsp), %xmm4
	movsd	88(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	movsd	32(%rsp), %xmm7
	mulsd	%xmm3, %xmm7
	subsd	%xmm7, %xmm6
	divsd	%xmm6, %xmm4
	movsd	%xmm4, 408(%rsp)
	movsd	32(%rsp), %xmm7
	mulsd	%xmm3, %xmm7
	movapd	%xmm4, %xmm8
	subsd	40(%rsp), %xmm8
	mulsd	%xmm8, %xmm7
	addsd	64(%rsp), %xmm7
	movsd	%xmm7, 416(%rsp)
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm4
	jb	hllc_right
	movsd	472(%rsp), %xmm0
	movsd	%xmm0, 400(%rsp)
	leaq	32(%rsp), %rsi
	leaq	208(%rsp), %rdi
	leaq	288(%rsp), %rdx
	jmp	star
hllc_right:
	movsd	480(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	use_FR
	movsd	%xmm0, 400(%rsp)
	leaq	88(%rsp), %rsi
	leaq	248(%rsp), %rdi
	leaq	328(%rsp), %rdx
star:
	movsd	400(%rsp), %xmm8
	movsd	408(%rsp), %xmm9
	movsd	416(%rsp), %xmm10
	movsd	8(%rsi), %xmm1
	movapd	%xmm8, %xmm11
	subsd	%xmm9, %xmm11
	movapd	%xmm8, %xmm12
	subsd	%xmm1, %xmm12
	divsd	%xmm11, %xmm12
	movsd	(%rsi), %xmm0
	movapd	%xmm0, %xmm13
	mulsd	%xmm12, %xmm13
	subsd	(%rdi), %xmm13
	mulsd	%xmm8, %xmm13
	addsd	(%rdx), %xmm13
	movsd	%xmm13, 424(%rsp)
	movapd	%xmm0, %xmm13
	mulsd	%xmm12, %xmm13
	mulsd	%xmm9, %xmm13
	subsd	8(%rdi), %xmm13
	mulsd	%xmm8, %xmm13
	addsd	8(%rdx), %xmm13
	movsd	%xmm13, 432(%rsp)
	movsd	16(%rdi), %xmm13
	mulsd	%xmm12, %xmm13
	subsd	16(%rdi), %xmm13
	mulsd	%xmm8, %xmm13
	addsd	16(%rdx), %xmm13
	movsd	%xmm13, 440(%rsp)
	movsd	24(%rdi), %xmm13
	mulsd	%xmm12, %xmm13
	subsd	24(%rdi), %xmm13
	mulsd	%xmm8, %xmm13
	addsd	24(%rdx), %xmm13
	movsd	%xmm13, 448(%rsp)
	movapd	%xmm10, %xmm13
	mulsd	%xmm9, %xmm13
	movsd	32(%rsi), %xmm14
	mulsd	%xmm1, %xmm14
	subsd	%xmm14, %xmm13
	divsd	%xmm11, %xmm13
	movsd	32(%rdi), %xmm14
	mulsd	%xmm12, %xmm14
	addsd	%xmm14, %xmm13
	subsd	32(%rdi), %xmm13
	mulsd	%xmm8, %xmm13
	addsd	32(%rdx), %xmm13
	movsd	%xmm13, 456(%rsp)
	jmp	visc

use_FL:
	leaq	288(%rsp), %rsi
	jmp	copyF
use_FR:
	leaq	328(%rsp), %rsi
copyF:
	xorl	%ecx, %ecx
copyF_loop:
	movq	(%rsi,%rcx,8), %rax
	movq	%rax, 424(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jb	copyF_loop
	jmp	visc

zero_flux:
	xorl	%eax, %eax
	movq	%rax, 424(%rsp)
	movq	%rax, 432(%rsp)
	movq	%rax, 440(%rsp)
	movq	%rax, 448(%rsp)
	movq	%rax, 456(%rsp)

visc:
	CONSQ	-56, 208
	CONSQ	0, 248
	movsd	-48(%r8), %xmm0
	subsd	8(%r8), %xmm0
	pxor	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	24(%rsp), %xmm0
	imulq	$40, %r12, %rax
	addq	%rbp, %rax
	xorl	%ecx, %ecx
visc_loop:
	movsd	208(%rsp,%rcx,8), %xmm1
	subsd	248(%rsp,%rcx,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	424(%rsp,%rcx,8), %xmm1
	movsd	%xmm1, (%rax,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jb	visc_loop

copyR:
	xorl	%ecx, %ecx
copyR_loop:
	movq	144(%rsp,%rcx,8), %rax
	movq	%rax, 32(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jb	copyR_loop
	incq	%r12
	cmpq	%r13, %r12
	jle	loop_top

	addq	$536, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_faceflux, .-spark_faceflux

	.section .rodata
	.balign 16
absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.balign 8
c1e99:	.double	1e-99
eps:	.double	1e-36
one:	.double	1.0
half:	.double	0.5
quarter:	.double	0.25
c1312:	.double	1.08333333333333333333
three:	.double	3.0
five:	.double	5.0
six:	.double	6.0
seven:	.double	7.0
eleven:	.double	11.0
c01:	.double	0.1
c03:	.double	0.3
c06:	.double	0.6
c085:	.double	0.85
c075:	.double	0.75

	.section .note.GNU-stack,"",@progbits
