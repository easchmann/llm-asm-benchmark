	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# stack frame layout (relative to %rsp after prologue)
#   0   prevR[7]  (right state of cell c-1)  = L
#   56  left[7]   (left state of cell c)     = R
#   112 right[7]  (right state of cell c)
#   168 flat, 176 1-flat, 184 tiny, 192 smalldens, 200 smallpres, 208 cvisc
#   216 (0.85-0.75), 224 UL[5], 264 UR[5], 304 FL[5], 344 FR[5], 384 F[5]
#   432 13/12

.macro WENO k
	vmovsd	8*\k-112(%rbx),%xmm0
	vmovsd	8*\k-56(%rbx),%xmm1
	vmovsd	8*\k(%rbx),%xmm2
	vmovsd	8*\k+56(%rbx),%xmm3
	vmovsd	8*\k+112(%rbx),%xmm4
	# b1
	vaddsd	%xmm1,%xmm1,%xmm5
	vsubsd	%xmm5,%xmm0,%xmm5
	vaddsd	%xmm2,%xmm5,%xmm5
	vmulsd	%xmm5,%xmm5,%xmm5
	vmulsd	432(%rsp),%xmm5,%xmm5
	vmulsd	c4(%rip),%xmm1,%xmm6
	vsubsd	%xmm6,%xmm0,%xmm6
	vmulsd	c3(%rip),%xmm2,%xmm7
	vaddsd	%xmm7,%xmm6,%xmm6
	vmulsd	%xmm6,%xmm6,%xmm6
	vmulsd	quarter(%rip),%xmm6,%xmm6
	vaddsd	%xmm6,%xmm5,%xmm5
	# b2
	vaddsd	%xmm2,%xmm2,%xmm6
	vsubsd	%xmm6,%xmm1,%xmm6
	vaddsd	%xmm3,%xmm6,%xmm6
	vmulsd	%xmm6,%xmm6,%xmm6
	vmulsd	432(%rsp),%xmm6,%xmm6
	vsubsd	%xmm3,%xmm1,%xmm7
	vmulsd	%xmm7,%xmm7,%xmm7
	vmulsd	quarter(%rip),%xmm7,%xmm7
	vaddsd	%xmm7,%xmm6,%xmm6
	# b3
	vaddsd	%xmm3,%xmm3,%xmm7
	vsubsd	%xmm7,%xmm2,%xmm7
	vaddsd	%xmm4,%xmm7,%xmm7
	vmulsd	%xmm7,%xmm7,%xmm7
	vmulsd	432(%rsp),%xmm7,%xmm7
	vmulsd	c3(%rip),%xmm2,%xmm8
	vmulsd	c4(%rip),%xmm3,%xmm9
	vsubsd	%xmm9,%xmm8,%xmm8
	vaddsd	%xmm4,%xmm8,%xmm8
	vmulsd	%xmm8,%xmm8,%xmm8
	vmulsd	quarter(%rip),%xmm8,%xmm8
	vaddsd	%xmm8,%xmm7,%xmm7
	# tau, c1..c3
	vsubsd	%xmm7,%xmm5,%xmm8
	vandpd	%xmm15,%xmm8,%xmm8
	vaddsd	eps(%rip),%xmm5,%xmm5
	vdivsd	%xmm5,%xmm8,%xmm5
	vaddsd	one(%rip),%xmm5,%xmm5
	vaddsd	eps(%rip),%xmm6,%xmm6
	vdivsd	%xmm6,%xmm8,%xmm6
	vaddsd	one(%rip),%xmm6,%xmm6
	vaddsd	eps(%rip),%xmm7,%xmm7
	vdivsd	%xmm7,%xmm8,%xmm7
	vaddsd	one(%rip),%xmm7,%xmm7
	# right weights
	vmulsd	d01(%rip),%xmm5,%xmm9
	vmulsd	d06(%rip),%xmm6,%xmm10
	vmulsd	d03(%rip),%xmm7,%xmm11
	vaddsd	%xmm10,%xmm9,%xmm12
	vaddsd	%xmm11,%xmm12,%xmm12
	vdivsd	%xmm12,%xmm9,%xmm9
	vdivsd	%xmm12,%xmm10,%xmm10
	vdivsd	%xmm12,%xmm11,%xmm11
	vmulsd	c2(%rip),%xmm0,%xmm13
	vmulsd	c7(%rip),%xmm1,%xmm14
	vsubsd	%xmm14,%xmm13,%xmm13
	vmulsd	c11(%rip),%xmm2,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	vdivsd	c6(%rip),%xmm13,%xmm13
	vmulsd	%xmm9,%xmm13,%xmm13
	vmulsd	c5(%rip),%xmm2,%xmm14
	vsubsd	%xmm1,%xmm14,%xmm14
	vmulsd	c2(%rip),%xmm3,%xmm8
	vaddsd	%xmm8,%xmm14,%xmm14
	vdivsd	c6(%rip),%xmm14,%xmm14
	vmulsd	%xmm10,%xmm14,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	vmulsd	c2(%rip),%xmm2,%xmm14
	vmulsd	c5(%rip),%xmm3,%xmm8
	vaddsd	%xmm8,%xmm14,%xmm14
	vsubsd	%xmm4,%xmm14,%xmm14
	vdivsd	c6(%rip),%xmm14,%xmm14
	vmulsd	%xmm11,%xmm14,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	# left weights
	vmulsd	d03(%rip),%xmm5,%xmm9
	vmulsd	d06(%rip),%xmm6,%xmm10
	vmulsd	d01(%rip),%xmm7,%xmm11
	vaddsd	%xmm10,%xmm9,%xmm12
	vaddsd	%xmm11,%xmm12,%xmm12
	vdivsd	%xmm12,%xmm9,%xmm9
	vdivsd	%xmm12,%xmm10,%xmm10
	vdivsd	%xmm12,%xmm11,%xmm11
	vmulsd	c5(%rip),%xmm1,%xmm5
	vsubsd	%xmm0,%xmm5,%xmm5
	vmulsd	c2(%rip),%xmm2,%xmm14
	vaddsd	%xmm14,%xmm5,%xmm5
	vdivsd	c6(%rip),%xmm5,%xmm5
	vmulsd	%xmm9,%xmm5,%xmm5
	vmulsd	c2(%rip),%xmm1,%xmm14
	vmulsd	c5(%rip),%xmm2,%xmm8
	vaddsd	%xmm8,%xmm14,%xmm14
	vsubsd	%xmm3,%xmm14,%xmm14
	vdivsd	c6(%rip),%xmm14,%xmm14
	vmulsd	%xmm10,%xmm14,%xmm14
	vaddsd	%xmm14,%xmm5,%xmm5
	vmulsd	c11(%rip),%xmm2,%xmm14
	vmulsd	c7(%rip),%xmm3,%xmm8
	vsubsd	%xmm8,%xmm14,%xmm14
	vmulsd	c2(%rip),%xmm4,%xmm8
	vaddsd	%xmm8,%xmm14,%xmm14
	vdivsd	c6(%rip),%xmm14,%xmm14
	vmulsd	%xmm11,%xmm14,%xmm14
	vaddsd	%xmm14,%xmm5,%xmm5
	# flattening blend
	vmovsd	168(%rsp),%xmm8
	vmovsd	176(%rsp),%xmm9
	vmulsd	%xmm9,%xmm2,%xmm14
	vmulsd	%xmm8,%xmm13,%xmm13
	vaddsd	%xmm14,%xmm13,%xmm13
	vmulsd	%xmm8,%xmm5,%xmm5
	vaddsd	%xmm14,%xmm5,%xmm5
	# monotonicity
	vsubsd	%xmm2,%xmm13,%xmm10
	vsubsd	%xmm5,%xmm2,%xmm11
	vmulsd	%xmm11,%xmm10,%xmm10
	vxorpd	%xmm11,%xmm11,%xmm11
	vcmplesd %xmm11,%xmm10,%xmm10
	vblendvpd %xmm10,%xmm2,%xmm13,%xmm13
	vblendvpd %xmm10,%xmm2,%xmm5,%xmm5
	vmovsd	%xmm13,112+8*\k(%rsp)
	vmovsd	%xmm5,56+8*\k(%rsp)
.endm

.macro CONS b, uo, fo, e
	vmovsd	\b(%rsp),%xmm8
	vmovsd	\b+8(%rsp),%xmm9
	vmovsd	%xmm8,\uo(%rsp)
	vmulsd	%xmm9,%xmm8,%xmm10
	vmovsd	%xmm10,\uo+8(%rsp)
	vmovsd	%xmm10,\fo(%rsp)
	vmulsd	\b+16(%rsp),%xmm8,%xmm11
	vmovsd	%xmm11,\uo+16(%rsp)
	vmulsd	\b+16(%rsp),%xmm10,%xmm12
	vmovsd	%xmm12,\fo+16(%rsp)
	vmulsd	\b+24(%rsp),%xmm8,%xmm11
	vmovsd	%xmm11,\uo+24(%rsp)
	vmulsd	\b+24(%rsp),%xmm10,%xmm12
	vmovsd	%xmm12,\fo+24(%rsp)
	vmovsd	\e,\uo+32(%rsp)
	vmulsd	%xmm9,%xmm10,%xmm13
	vaddsd	\b+32(%rsp),%xmm13,%xmm13
	vmovsd	%xmm13,\fo+8(%rsp)
	vaddsd	\b+32(%rsp),\e,%xmm13
	vmulsd	%xmm9,%xmm13,%xmm13
	vmovsd	%xmm13,\fo+32(%rsp)
.endm

.macro ENERGY b, dst
	vmovsd	\b+8(%rsp),%xmm8
	vmulsd	%xmm8,%xmm8,%xmm8
	vmovsd	\b+16(%rsp),%xmm9
	vmulsd	%xmm9,%xmm9,%xmm9
	vaddsd	%xmm9,%xmm8,%xmm8
	vmovsd	\b+24(%rsp),%xmm9
	vmulsd	%xmm9,%xmm9,%xmm9
	vaddsd	%xmm9,%xmm8,%xmm8
	vmovsd	\b(%rsp),%xmm9
	vmulsd	half(%rip),%xmm9,%xmm9
	vmulsd	%xmm8,%xmm9,%xmm9
	vaddsd	\b+48(%rsp),%xmm9,\dst
.endm

.macro FIN o, r
	vsubsd	\o(%rdx),\r,%xmm13
	vmulsd	%xmm6,%xmm13,%xmm13
	vaddsd	\o(%rcx),%xmm13,%xmm13
	vmovsd	%xmm13,384+\o(%rsp)
.endm

.macro CVEC off, a, b, c, d, e
	vmovsd	\off(%rbx),\a
	vmovsd	\off+8(%rbx),%xmm13
	vmulsd	\a,%xmm13,\b
	vmovsd	\off+16(%rbx),%xmm13
	vmulsd	\a,%xmm13,\c
	vmovsd	\off+24(%rbx),%xmm13
	vmulsd	\a,%xmm13,\d
	vmovsd	\off+8(%rbx),%xmm13
	vmulsd	%xmm13,%xmm13,%xmm13
	vmovsd	\off+16(%rbx),%xmm14
	vmulsd	%xmm14,%xmm14,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	vmovsd	\off+24(%rbx),%xmm14
	vmulsd	%xmm14,%xmm14,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	vmulsd	half(%rip),\a,%xmm14
	vmulsd	%xmm13,%xmm14,%xmm13
	vaddsd	\off+48(%rbx),%xmm13,\e
.endm

.macro FINV o, ra, rb
	vsubsd	\rb,\ra,%xmm13
	vmulsd	%xmm2,%xmm13,%xmm13
	vaddsd	384+\o(%rsp),%xmm13,%xmm13
	vmovsd	%xmm13,\o(%r14)
.endm

spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$448,%rsp
	vmovsd	%xmm0,184(%rsp)
	vmovsd	%xmm1,192(%rsp)
	vmovsd	%xmm2,200(%rsp)
	vmovsd	%xmm3,208(%rsp)
	vmovsd	c085(%rip),%xmm4
	vsubsd	c075(%rip),%xmm4,%xmm4
	vmovsd	%xmm4,216(%rsp)
	vmovsd	c13(%rip),%xmm4
	vdivsd	c12(%rip),%xmm4,%xmm4
	vmovsd	%xmm4,432(%rsp)
	vpcmpeqd %xmm15,%xmm15,%xmm15
	vpsrlq	$1,%xmm15,%xmm15
	movq	%rcx,%r15
	movq	%r8,%r14
	movq	%rdx,%r13
	leaq	168(%rsi),%rbx
	leaq	2(%rdi),%r12
	movl	$1,%ebp

.Lloop:
	# ---- flattening coefficient for cell c ----
	vmovsd	one(%rip),%xmm14
.irp o,-56,0,56
	vmovsd	\o+88(%rbx),%xmm0
	vsubsd	\o-24(%rbx),%xmm0,%xmm0
	vandpd	%xmm15,%xmm0,%xmm0
	vmovsd	\o+144(%rbx),%xmm1
	vsubsd	\o-80(%rbx),%xmm1,%xmm1
	vandpd	%xmm15,%xmm1,%xmm1
	vmaxsd	c1e99(%rip),%xmm1,%xmm1
	vdivsd	%xmm1,%xmm0,%xmm1
	vmovsd	\o+40(%rbx),%xmm2
	vmulsd	\o+32(%rbx),%xmm2,%xmm2
	vdivsd	%xmm2,%xmm0,%xmm2
	vmovsd	c085(%rip),%xmm3
	vsubsd	%xmm1,%xmm3,%xmm3
	vdivsd	216(%rsp),%xmm3,%xmm3
	vminsd	one(%rip),%xmm3,%xmm3
	vxorpd	%xmm4,%xmm4,%xmm4
	vmaxsd	%xmm4,%xmm3,%xmm3
	vmovsd	\o+64(%rbx),%xmm5
	vcmpltsd \o-48(%rbx),%xmm5,%xmm7
	vmovsd	c075(%rip),%xmm6
	vsubsd	%xmm2,%xmm6,%xmm6
	vdivsd	half(%rip),%xmm6,%xmm6
	vminsd	one(%rip),%xmm6,%xmm6
	vmaxsd	%xmm3,%xmm6,%xmm6
	vmovsd	one(%rip),%xmm9
	vblendvpd %xmm7,%xmm6,%xmm9,%xmm3
	vminsd	%xmm3,%xmm14,%xmm14
.endr
	vmovsd	%xmm14,168(%rsp)
	vmovsd	one(%rip),%xmm0
	vsubsd	%xmm14,%xmm0,%xmm0
	vmovsd	%xmm0,176(%rsp)

	# ---- WENO reconstruction ----
.irp k,0,1,2,3,4,5,6
	WENO	\k
.endr
	vmovsd	112(%rsp),%xmm0
	vmaxsd	192(%rsp),%xmm0,%xmm0
	vmovsd	%xmm0,112(%rsp)
	vmovsd	56(%rsp),%xmm0
	vmaxsd	192(%rsp),%xmm0,%xmm0
	vmovsd	%xmm0,56(%rsp)
	vmovsd	144(%rsp),%xmm0
	vmaxsd	200(%rsp),%xmm0,%xmm0
	vmovsd	%xmm0,144(%rsp)
	vmovsd	88(%rsp),%xmm0
	vmaxsd	200(%rsp),%xmm0,%xmm0
	vmovsd	%xmm0,88(%rsp)

	testq	%rbp,%rbp
	jnz	.Lnext

	# ---- Riemann solver ----
	vmovsd	0(%rsp),%xmm0
	vucomisd 184(%rsp),%xmm0
	jb	.Lzero
	vmovsd	56(%rsp),%xmm0
	vucomisd 184(%rsp),%xmm0
	jb	.Lzero
	vmovsd	32(%rsp),%xmm0
	vucomisd 184(%rsp),%xmm0
	jb	.Lzero
	vmovsd	88(%rsp),%xmm0
	vucomisd 184(%rsp),%xmm0
	jb	.Lzero

	vmovsd	40(%rsp),%xmm0
	vmulsd	32(%rsp),%xmm0,%xmm0
	vdivsd	0(%rsp),%xmm0,%xmm0
	vsqrtsd	%xmm0,%xmm0,%xmm0
	vmovsd	96(%rsp),%xmm1
	vmulsd	88(%rsp),%xmm1,%xmm1
	vdivsd	56(%rsp),%xmm1,%xmm1
	vsqrtsd	%xmm1,%xmm1,%xmm1
	vmovsd	8(%rsp),%xmm2
	vsubsd	%xmm0,%xmm2,%xmm2
	vmovsd	64(%rsp),%xmm3
	vsubsd	%xmm1,%xmm3,%xmm3
	vminsd	%xmm3,%xmm2,%xmm2
	vmovsd	8(%rsp),%xmm4
	vaddsd	%xmm0,%xmm4,%xmm4
	vmovsd	64(%rsp),%xmm5
	vaddsd	%xmm1,%xmm5,%xmm5
	vmaxsd	%xmm5,%xmm4,%xmm4
	ENERGY	0,%xmm6
	ENERGY	56,%xmm7
	CONS	0,224,304,%xmm6
	CONS	56,264,344,%xmm7

	testq	%r15,%r15
	jz	.Lnonhyb
	cmpq	$0,-8(%r13)
	jne	.Lhyb
	cmpq	$0,(%r13)
	je	.Lnonhyb
.Lhyb:
	vxorpd	%xmm0,%xmm0,%xmm0
	vucomisd %xmm0,%xmm2
	ja	.LcopyFL
	vucomisd %xmm4,%xmm0
	ja	.LcopyFR
	vsubsd	%xmm2,%xmm4,%xmm5
	vmulsd	%xmm2,%xmm4,%xmm6
.irp o,0,8,16,24,32
	vmovsd	304+\o(%rsp),%xmm7
	vmulsd	%xmm4,%xmm7,%xmm7
	vmovsd	344+\o(%rsp),%xmm8
	vmulsd	%xmm2,%xmm8,%xmm8
	vsubsd	%xmm8,%xmm7,%xmm7
	vmovsd	264+\o(%rsp),%xmm8
	vsubsd	224+\o(%rsp),%xmm8,%xmm8
	vmulsd	%xmm8,%xmm6,%xmm8
	vaddsd	%xmm8,%xmm7,%xmm7
	vdivsd	%xmm5,%xmm7,%xmm7
	vmovsd	%xmm7,384+\o(%rsp)
.endr
	jmp	.Lvisc

.Lnonhyb:
	vxorpd	%xmm0,%xmm0,%xmm0
	vucomisd %xmm0,%xmm2
	jae	.LcopyFL
	vsubsd	64(%rsp),%xmm4,%xmm5
	vsubsd	8(%rsp),%xmm2,%xmm6
	vmovsd	56(%rsp),%xmm7
	vmulsd	%xmm5,%xmm7,%xmm7
	vmovsd	0(%rsp),%xmm8
	vmulsd	%xmm6,%xmm8,%xmm9
	vsubsd	%xmm9,%xmm7,%xmm7
	vmovsd	56(%rsp),%xmm10
	vmulsd	64(%rsp),%xmm10,%xmm10
	vmulsd	%xmm5,%xmm10,%xmm10
	vmovsd	0(%rsp),%xmm11
	vmulsd	8(%rsp),%xmm11,%xmm11
	vmulsd	%xmm6,%xmm11,%xmm11
	vsubsd	%xmm11,%xmm10,%xmm10
	vaddsd	32(%rsp),%xmm10,%xmm10
	vsubsd	88(%rsp),%xmm10,%xmm10
	vdivsd	%xmm7,%xmm10,%xmm1
	vsubsd	8(%rsp),%xmm1,%xmm10
	vmulsd	%xmm10,%xmm9,%xmm5
	vaddsd	32(%rsp),%xmm5,%xmm5
	vucomisd %xmm0,%xmm1
	jae	.LuseL
	vucomisd %xmm0,%xmm4
	jae	.LuseR
	jmp	.LcopyFR
.LuseL:
	movq	%rsp,%rax
	leaq	224(%rsp),%rdx
	leaq	304(%rsp),%rcx
	vmovapd	%xmm2,%xmm6
	jmp	.Lstar
.LuseR:
	leaq	56(%rsp),%rax
	leaq	264(%rsp),%rdx
	leaq	344(%rsp),%rcx
	vmovapd	%xmm4,%xmm6
.Lstar:
	vsubsd	%xmm1,%xmm6,%xmm3
	vsubsd	8(%rax),%xmm6,%xmm7
	vmovsd	(%rax),%xmm8
	vmulsd	%xmm7,%xmm8,%xmm8
	vdivsd	%xmm3,%xmm8,%xmm8
	vmulsd	%xmm1,%xmm8,%xmm9
	vmovsd	16(%rdx),%xmm10
	vmulsd	%xmm7,%xmm10,%xmm10
	vdivsd	%xmm3,%xmm10,%xmm10
	vmovsd	24(%rdx),%xmm11
	vmulsd	%xmm7,%xmm11,%xmm11
	vdivsd	%xmm3,%xmm11,%xmm11
	vmovsd	32(%rdx),%xmm12
	vmulsd	%xmm7,%xmm12,%xmm12
	vdivsd	%xmm3,%xmm12,%xmm12
	vmulsd	%xmm1,%xmm5,%xmm13
	vmovsd	32(%rax),%xmm14
	vmulsd	8(%rax),%xmm14,%xmm14
	vsubsd	%xmm14,%xmm13,%xmm13
	vdivsd	%xmm3,%xmm13,%xmm13
	vaddsd	%xmm13,%xmm12,%xmm12
	FIN	0,%xmm8
	FIN	8,%xmm9
	FIN	16,%xmm10
	FIN	24,%xmm11
	FIN	32,%xmm12
	jmp	.Lvisc

.LcopyFL:
.irp o,0,8,16,24,32
	vmovsd	304+\o(%rsp),%xmm0
	vmovsd	%xmm0,384+\o(%rsp)
.endr
	jmp	.Lvisc
.LcopyFR:
.irp o,0,8,16,24,32
	vmovsd	344+\o(%rsp),%xmm0
	vmovsd	%xmm0,384+\o(%rsp)
.endr
	jmp	.Lvisc
.Lzero:
	vxorpd	%xmm0,%xmm0,%xmm0
.irp o,0,8,16,24,32
	vmovsd	%xmm0,384+\o(%rsp)
.endr

.Lvisc:
	vmovsd	8(%rbx),%xmm0
	vsubsd	-48(%rbx),%xmm0,%xmm0
	vxorpd	%xmm1,%xmm1,%xmm1
	vsubsd	%xmm0,%xmm1,%xmm0
	vmaxsd	%xmm1,%xmm0,%xmm0
	vmulsd	208(%rsp),%xmm0,%xmm2
	CVEC	-56,%xmm3,%xmm4,%xmm5,%xmm6,%xmm7
	CVEC	0,%xmm8,%xmm9,%xmm10,%xmm11,%xmm12
	FINV	0,%xmm3,%xmm8
	FINV	8,%xmm4,%xmm9
	FINV	16,%xmm5,%xmm10
	FINV	24,%xmm6,%xmm11
	FINV	32,%xmm7,%xmm12
	addq	$40,%r14

.Lnext:
.irp i,0,8,16,24,32,40,48
	vmovsd	112+\i(%rsp),%xmm0
	vmovsd	%xmm0,\i(%rsp)
.endr
	xorl	%ebp,%ebp
	addq	$56,%rbx
	addq	$8,%r13
	decq	%r12
	jnz	.Lloop

	vzeroupper
	addq	$448,%rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.align 8
one:	.double 1.0
half:	.double 0.5
quarter:.double 0.25
c085:	.double 0.85
c075:	.double 0.75
c1e99:	.double 1e-99
eps:	.double 1e-36
c12:	.double 12.0
c13:	.double 13.0
d01:	.double 0.1
d03:	.double 0.3
d06:	.double 0.6
c2:	.double 2.0
c3:	.double 3.0
c4:	.double 4.0
c5:	.double 5.0
c6:	.double 6.0
c7:	.double 7.0
c11:	.double 11.0
	.section .note.GNU-stack,"",@progbits
