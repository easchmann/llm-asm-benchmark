	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# ---- macros ----
.macro SIDE b, uo, fo, co
	vmovsd	\b+0(%rsp), %xmm0
	vmovsd	\b+8(%rsp), %xmm1
	vmovsd	\b+16(%rsp), %xmm2
	vmovsd	\b+24(%rsp), %xmm3
	vmovsd	\b+32(%rsp), %xmm4
	vmovsd	\b+40(%rsp), %xmm5
	vmovsd	\b+48(%rsp), %xmm6
	vmulsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm0, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7
	vmovsd	%xmm7, \co(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm7
	vmulsd	%xmm2, %xmm2, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	HALF(%rip), %xmm0, %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	%xmm6, %xmm8, %xmm8
	vmulsd	%xmm0, %xmm1, %xmm9
	vmulsd	%xmm0, %xmm2, %xmm10
	vmulsd	%xmm0, %xmm3, %xmm11
	vmovsd	%xmm0, \uo+0(%rsp)
	vmovsd	%xmm9, \uo+8(%rsp)
	vmovsd	%xmm10, \uo+16(%rsp)
	vmovsd	%xmm11, \uo+24(%rsp)
	vmovsd	%xmm8, \uo+32(%rsp)
	vmovsd	%xmm9, \fo+0(%rsp)
	vmulsd	%xmm1, %xmm9, %xmm12
	vaddsd	%xmm4, %xmm12, %xmm12
	vmovsd	%xmm12, \fo+8(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm12
	vmovsd	%xmm12, \fo+16(%rsp)
	vmulsd	%xmm1, %xmm11, %xmm12
	vmovsd	%xmm12, \fo+24(%rsp)
	vaddsd	%xmm4, %xmm8, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	vmovsd	%xmm12, \fo+32(%rsp)
.endm

.macro OUT k, r, uo, fo, s
	vsubsd	\uo+\k(%rsp), \r, \r
	vmulsd	\s, \r, \r
	vaddsd	\fo+\k(%rsp), \r, \r
	vmovsd	\r, 160+\k(%rsp)
.endm

.macro STAR b, uo, fo, s
	vmovsd	\b+0(%rsp), %xmm0
	vmovsd	\b+8(%rsp), %xmm2
	vmovsd	\b+32(%rsp), %xmm6
	vmovsd	376(%rsp), %xmm13
	vmovsd	400(%rsp), %xmm14
	vsubsd	%xmm2, \s, %xmm7
	vsubsd	%xmm13, \s, %xmm8
	vmulsd	%xmm7, %xmm0, %xmm9
	vdivsd	%xmm8, %xmm9, %xmm9
	vmulsd	%xmm13, %xmm9, %xmm10
	vmovsd	\uo+16(%rsp), %xmm11
	vmulsd	%xmm7, %xmm11, %xmm11
	vdivsd	%xmm8, %xmm11, %xmm11
	vmovsd	\uo+24(%rsp), %xmm12
	vmulsd	%xmm7, %xmm12, %xmm12
	vdivsd	%xmm8, %xmm12, %xmm12
	vmovsd	\uo+32(%rsp), %xmm15
	vmulsd	%xmm7, %xmm15, %xmm15
	vmulsd	%xmm13, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm15, %xmm15
	vmulsd	%xmm2, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm15, %xmm15
	vdivsd	%xmm8, %xmm15, %xmm15
	OUT 0, %xmm9, \uo, \fo, \s
	OUT 8, %xmm10, \uo, \fo, \s
	OUT 16, %xmm11, \uo, \fo, \s
	OUT 24, %xmm12, \uo, \fo, \s
	OUT 32, %xmm15, \uo, \fo, \s
.endm

.macro WCELL o, r0, r1, r2, r3, r4
	vmovsd	\o+0(%r9), \r0
	vmovsd	\o+8(%r9), %xmm12
	vmovsd	\o+16(%r9), %xmm13
	vmovsd	\o+24(%r9), %xmm14
	vmulsd	%xmm12, %xmm12, %xmm15
	vmulsd	%xmm13, %xmm13, \r4
	vaddsd	\r4, %xmm15, %xmm15
	vmulsd	%xmm14, %xmm14, \r4
	vaddsd	\r4, %xmm15, %xmm15
	vmulsd	HALF(%rip), \r0, \r4
	vmulsd	%xmm15, \r4, \r4
	vaddsd	\o+48(%r9), \r4, \r4
	vmulsd	\r0, %xmm12, \r1
	vmulsd	\r0, %xmm13, \r2
	vmulsd	\r0, %xmm14, \r3
.endm

.macro VOUT k, a, b
	vsubsd	\b, \a, \a
	vmulsd	%xmm0, \a, \a
	vaddsd	160+\k(%rsp), \a, \a
	vmovsd	\a, \k(%rbp)
.endm

.macro FLOORV off, reg
	vmovsd	\off(%rsp), %xmm0
	vmaxsd	%xmm0, \reg, %xmm0
	vmovsd	%xmm0, \off(%rsp)
.endm

spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$432, %rsp
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbp
	vmovsd	%xmm0, 112(%rsp)
	vmovsd	%xmm1, 120(%rsp)
	vmovsd	%xmm2, 128(%rsp)
	vmovsd	%xmm3, 136(%rsp)
	xorl	%ebx, %ebx

.Lface:
	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %r9
	leaq	-56(%r9), %rdi
	call	.Lft
	vmovapd	%xmm0, %xmm8
	movq	%r9, %rdi
	call	.Lft
	vmovapd	%xmm0, %xmm9
	leaq	56(%r9), %rdi
	call	.Lft
	vmovapd	%xmm0, %xmm10
	leaq	112(%r9), %rdi
	call	.Lft
	vmovapd	%xmm0, %xmm11
	vminsd	%xmm9, %xmm8, %xmm12
	vminsd	%xmm10, %xmm12, %xmm15
	vminsd	%xmm10, %xmm9, %xmm13
	vminsd	%xmm11, %xmm13, %xmm14
	vmovsd	%xmm14, 144(%rsp)
	xorl	%ecx, %ecx
1:
	leaq	(%r9,%rcx,8), %rdi
	call	.Lrv
	vmovsd	%xmm0, (%rsp,%rcx,8)
	incl	%ecx
	cmpl	$7, %ecx
	jb	1b
	vmovsd	144(%rsp), %xmm15
	xorl	%ecx, %ecx
2:
	leaq	56(%r9,%rcx,8), %rdi
	call	.Lrv
	vmovsd	%xmm1, 56(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$7, %ecx
	jb	2b

	# shock flag
	xorl	%r10d, %r10d
	cmpq	$0, (%r14,%rbx,8)
	jne	3f
	cmpq	$0, 8(%r14,%rbx,8)
	je	4f
3:	movl	$1, %r10d
4:
	vmovsd	120(%rsp), %xmm14
	vmovsd	128(%rsp), %xmm15
	FLOORV 0, %xmm14
	FLOORV 56, %xmm14
	FLOORV 32, %xmm15
	FLOORV 88, %xmm15

	# tiny checks
	vmovsd	112(%rsp), %xmm0
	vucomisd 0(%rsp), %xmm0
	ja	.Lzero
	vucomisd 32(%rsp), %xmm0
	ja	.Lzero
	vucomisd 56(%rsp), %xmm0
	ja	.Lzero
	vucomisd 88(%rsp), %xmm0
	ja	.Lzero

	SIDE 0, 200, 280, 384
	SIDE 56, 240, 320, 392

	vmovsd	8(%rsp), %xmm0
	vsubsd	384(%rsp), %xmm0, %xmm1
	vmovsd	64(%rsp), %xmm2
	vsubsd	392(%rsp), %xmm2, %xmm3
	vminsd	%xmm3, %xmm1, %xmm1
	vaddsd	384(%rsp), %xmm0, %xmm4
	vaddsd	392(%rsp), %xmm2, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm1, 360(%rsp)
	vmovsd	%xmm4, 368(%rsp)

	testq	%r15, %r15
	jz	.Lhllc
	testl	%r10d, %r10d
	jz	.Lhllc
	# HLL hybrid
	vxorpd	%xmm7, %xmm7, %xmm7
	vucomisd %xmm7, %xmm1
	ja	.Lcopyfl
	vucomisd %xmm4, %xmm7
	ja	.Lcopyfr
	vmulsd	%xmm4, %xmm1, %xmm8
	vsubsd	%xmm1, %xmm4, %xmm9
	xorl	%ecx, %ecx
5:
	vmovsd	280(%rsp,%rcx,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	320(%rsp,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm0, %xmm0
	vmovsd	240(%rsp,%rcx,8), %xmm2
	vsubsd	200(%rsp,%rcx,8), %xmm2, %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm9, %xmm0, %xmm0
	vmovsd	%xmm0, 160(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jb	5b
	jmp	.Lvisc

.Lhllc:
	vxorpd	%xmm7, %xmm7, %xmm7
	vucomisd %xmm7, %xmm1
	jae	.Lcopyfl
	vmovsd	0(%rsp), %xmm0
	vmovsd	8(%rsp), %xmm2
	vmovsd	56(%rsp), %xmm3
	vmovsd	64(%rsp), %xmm5
	vsubsd	%xmm5, %xmm4, %xmm6
	vsubsd	%xmm2, %xmm1, %xmm8
	vmulsd	%xmm6, %xmm3, %xmm9
	vmulsd	%xmm8, %xmm0, %xmm10
	vmulsd	%xmm5, %xmm3, %xmm11
	vmulsd	%xmm6, %xmm11, %xmm11
	vmulsd	%xmm2, %xmm0, %xmm12
	vmulsd	%xmm8, %xmm12, %xmm12
	vsubsd	%xmm12, %xmm11, %xmm11
	vaddsd	32(%rsp), %xmm11, %xmm11
	vsubsd	88(%rsp), %xmm11, %xmm11
	vsubsd	%xmm10, %xmm9, %xmm9
	vdivsd	%xmm9, %xmm11, %xmm13
	vmovsd	%xmm13, 376(%rsp)
	vsubsd	%xmm2, %xmm13, %xmm14
	vmulsd	%xmm10, %xmm14, %xmm14
	vaddsd	32(%rsp), %xmm14, %xmm14
	vmovsd	%xmm14, 400(%rsp)
	vxorpd	%xmm7, %xmm7, %xmm7
	vucomisd %xmm7, %xmm13
	jae	.LstarL
	vucomisd %xmm7, %xmm4
	jae	.LstarR
	jmp	.Lcopyfr
.LstarL:
	STAR 0, 200, 280, %xmm1
	jmp	.Lvisc
.LstarR:
	STAR 56, 240, 320, %xmm4
	jmp	.Lvisc

.Lcopyfl:
	xorl	%ecx, %ecx
6:	movq	280(%rsp,%rcx,8), %rax
	movq	%rax, 160(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jb	6b
	jmp	.Lvisc
.Lcopyfr:
	xorl	%ecx, %ecx
7:	movq	320(%rsp,%rcx,8), %rax
	movq	%rax, 160(%rsp,%rcx,8)
	incl	%ecx
	cmpl	$5, %ecx
	jb	7b
	jmp	.Lvisc

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, 160(%rsp)
	vmovsd	%xmm0, 168(%rsp)
	vmovsd	%xmm0, 176(%rsp)
	vmovsd	%xmm0, 184(%rsp)
	vmovsd	%xmm0, 192(%rsp)

.Lvisc:
	vmovsd	8(%r9), %xmm0
	vsubsd	64(%r9), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	136(%rsp), %xmm0, %xmm0
	WCELL 0, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6
	WCELL 56, %xmm7, %xmm8, %xmm9, %xmm10, %xmm11
	VOUT 0, %xmm2, %xmm7
	VOUT 8, %xmm3, %xmm8
	VOUT 16, %xmm4, %xmm9
	VOUT 24, %xmm5, %xmm10
	VOUT 32, %xmm6, %xmm11

	addq	$40, %rbp
	incq	%rbx
	cmpq	%r12, %rbx
	jbe	.Lface

	addq	$432, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

# ---- flattening helper: rdi = cell j ptr; returns f~ in xmm0; clobbers xmm0-7
.Lft:
	vmovsd	88(%rdi), %xmm0
	vsubsd	-24(%rdi), %xmm0, %xmm0
	vandpd	ABSM(%rip), %xmm0, %xmm0
	vmovsd	144(%rdi), %xmm1
	vsubsd	-80(%rdi), %xmm1, %xmm1
	vandpd	ABSM(%rip), %xmm1, %xmm1
	vmaxsd	ETA(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1
	vmovsd	40(%rdi), %xmm2
	vmulsd	32(%rdi), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm0, %xmm2
	vmovsd	C085(%rip), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	C085(%rip), %xmm4
	vsubsd	C075(%rip), %xmm4, %xmm4
	vdivsd	%xmm4, %xmm3, %xmm3
	vminsd	ONE(%rip), %xmm3, %xmm3
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm3, %xmm3
	vmovsd	C075(%rip), %xmm6
	vsubsd	%xmm2, %xmm6, %xmm6
	vmovsd	C075(%rip), %xmm7
	vsubsd	C025(%rip), %xmm7, %xmm7
	vdivsd	%xmm7, %xmm6, %xmm6
	vminsd	ONE(%rip), %xmm6, %xmm6
	vmaxsd	%xmm6, %xmm3, %xmm3
	vmovsd	-48(%rdi), %xmm4
	vucomisd 64(%rdi), %xmm4
	ja	1f
	vmovsd	ONE(%rip), %xmm0
	ret
1:	vmovapd	%xmm3, %xmm0
	ret

# ---- reconstruction helper: rdi = &q0 of variable, xmm15 = f
# returns xmm0 = q+, xmm1 = q-
.Lrv:
	vmovsd	-112(%rdi), %xmm0
	vmovsd	-56(%rdi), %xmm1
	vmovsd	(%rdi), %xmm2
	vmovsd	56(%rdi), %xmm3
	vmovsd	112(%rdi), %xmm4
	# beta1
	vaddsd	%xmm1, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm6
	vaddsd	%xmm2, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	K13(%rip), %xmm6, %xmm6
	vaddsd	%xmm5, %xmm5, %xmm7
	vsubsd	%xmm7, %xmm0, %xmm7
	vaddsd	%xmm2, %xmm2, %xmm8
	vaddsd	%xmm2, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	QUART(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm9
	# beta2
	vaddsd	%xmm2, %xmm2, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	K13(%rip), %xmm6, %xmm6
	vsubsd	%xmm3, %xmm1, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	QUART(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm10
	# beta3
	vaddsd	%xmm3, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm2, %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	K13(%rip), %xmm6, %xmm6
	vaddsd	%xmm5, %xmm5, %xmm7
	vsubsd	%xmm7, %xmm8, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	QUART(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm11
	# tau
	vsubsd	%xmm11, %xmm9, %xmm12
	vandpd	ABSM(%rip), %xmm12, %xmm12
	vmovsd	EPS36(%rip), %xmm13
	vaddsd	%xmm13, %xmm9, %xmm9
	vdivsd	%xmm9, %xmm12, %xmm9
	vaddsd	ONE(%rip), %xmm9, %xmm9
	vaddsd	%xmm13, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm12, %xmm10
	vaddsd	ONE(%rip), %xmm10, %xmm10
	vaddsd	%xmm13, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm12, %xmm11
	vaddsd	ONE(%rip), %xmm11, %xmm11
	# plus
	vmulsd	G01(%rip), %xmm9, %xmm5
	vmulsd	G06(%rip), %xmm10, %xmm6
	vmulsd	G03(%rip), %xmm11, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm8
	vaddsd	%xmm7, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm5, %xmm5
	vdivsd	%xmm8, %xmm6, %xmm6
	vdivsd	%xmm8, %xmm7, %xmm7
	vmulsd	C13(%rip), %xmm0, %xmm12
	vmulsd	C76(%rip), %xmm1, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmulsd	C116(%rip), %xmm2, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm5, %xmm5
	vmulsd	C56(%rip), %xmm2, %xmm12
	vmulsd	C16(%rip), %xmm1, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmulsd	C13(%rip), %xmm3, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm6, %xmm6
	vmulsd	C13(%rip), %xmm2, %xmm12
	vmulsd	C56(%rip), %xmm3, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmulsd	C16(%rip), %xmm4, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm7, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vmovsd	ONE(%rip), %xmm13
	vsubsd	%xmm15, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm5, %xmm14
	# minus
	vmulsd	G03(%rip), %xmm9, %xmm5
	vmulsd	G06(%rip), %xmm10, %xmm6
	vmulsd	G01(%rip), %xmm11, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm8
	vaddsd	%xmm7, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm5, %xmm5
	vdivsd	%xmm8, %xmm6, %xmm6
	vdivsd	%xmm8, %xmm7, %xmm7
	vmulsd	C56(%rip), %xmm1, %xmm12
	vmulsd	C16(%rip), %xmm0, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmulsd	C13(%rip), %xmm2, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm5, %xmm5
	vmulsd	C13(%rip), %xmm1, %xmm12
	vmulsd	C56(%rip), %xmm2, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmulsd	C16(%rip), %xmm3, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm6, %xmm6
	vmulsd	C116(%rip), %xmm2, %xmm12
	vmulsd	C76(%rip), %xmm3, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmulsd	C13(%rip), %xmm4, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm7, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vmovsd	ONE(%rip), %xmm13
	vsubsd	%xmm15, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm5, %xmm5
	# monotonicity check
	vsubsd	%xmm2, %xmm14, %xmm6
	vsubsd	%xmm5, %xmm2, %xmm7
	vmulsd	%xmm7, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vucomisd %xmm6, %xmm7
	jae	1f
	vmovapd	%xmm14, %xmm0
	vmovapd	%xmm5, %xmm1
	ret
1:	vmovapd	%xmm2, %xmm0
	vmovapd	%xmm2, %xmm1
	ret

	.size spark_faceflux, .-spark_faceflux

	.section .rodata
	.balign 16
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
ONE:	.double 1.0
HALF:	.double 0.5
ETA:	.double 1e-99
EPS36:	.double 1e-36
K13:	.double 1.0833333333333333
QUART:	.double 0.25
G01:	.double 0.1
G03:	.double 0.3
G06:	.double 0.6
C13:	.double 0.33333333333333331
C16:	.double 0.16666666666666666
C56:	.double 0.83333333333333337
C76:	.double 1.1666666666666667
C116:	.double 1.8333333333333333
C085:	.double 0.85
C075:	.double 0.75
C025:	.double 0.25

	.section .note.GNU-stack,"",@progbits
