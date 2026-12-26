	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

	.equ	OFF_C1, 168
	.equ	OFF_C2, 176
	.equ	OFF_C3, 184
	.equ	OFF_K1312, 192
	.equ	OFF_KD1, 200
	.equ	OFF_F, 208
	.equ	OFF_UL, 248
	.equ	OFF_UR, 288
	.equ	OFF_FL, 328
	.equ	OFF_FR, 368
	.equ	OFF_CL, 408
	.equ	OFF_CR, 416
	.equ	OFF_US, 424
	.equ	OFF_CA, 464
	.equ	OFF_CB, 504

# state macro: base offset b, U slot, F slot, c slot
.macro STATE b, U, F, Cs
	vmovsd	\b(%rbp),%xmm0
	vmovsd	\b+8(%rbp),%xmm1
	vmovsd	\b+16(%rbp),%xmm2
	vmovsd	\b+24(%rbp),%xmm3
	vmovsd	\b+32(%rbp),%xmm4
	vmulsd	%xmm1,%xmm1,%xmm5
	vmulsd	%xmm2,%xmm2,%xmm6
	vaddsd	%xmm6,%xmm5,%xmm5
	vmulsd	%xmm3,%xmm3,%xmm6
	vaddsd	%xmm6,%xmm5,%xmm5
	vmulsd	.LK05(%rip),%xmm0,%xmm6
	vmulsd	%xmm5,%xmm6,%xmm6
	vaddsd	\b+48(%rbp),%xmm6,%xmm6
	vmulsd	%xmm1,%xmm0,%xmm7
	vmovsd	%xmm0,\U(%rbp)
	vmovsd	%xmm7,\U+8(%rbp)
	vmulsd	%xmm2,%xmm0,%xmm5
	vmovsd	%xmm5,\U+16(%rbp)
	vmulsd	%xmm3,%xmm0,%xmm5
	vmovsd	%xmm5,\U+24(%rbp)
	vmovsd	%xmm6,\U+32(%rbp)
	vmovsd	%xmm7,\F(%rbp)
	vmulsd	%xmm1,%xmm7,%xmm5
	vaddsd	%xmm4,%xmm5,%xmm5
	vmovsd	%xmm5,\F+8(%rbp)
	vmulsd	%xmm2,%xmm7,%xmm5
	vmovsd	%xmm5,\F+16(%rbp)
	vmulsd	%xmm3,%xmm7,%xmm5
	vmovsd	%xmm5,\F+24(%rbp)
	vaddsd	%xmm4,%xmm6,%xmm5
	vmulsd	%xmm1,%xmm5,%xmm5
	vmovsd	%xmm5,\F+32(%rbp)
	vmovsd	\b+40(%rbp),%xmm5
	vmulsd	%xmm4,%xmm5,%xmm5
	vdivsd	%xmm0,%xmm5,%xmm5
	vsqrtsd	%xmm5,%xmm5,%xmm5
	vmovsd	%xmm5,\Cs(%rbp)
.endm

.macro TCHK off
	vmovsd	\off(%rbp),%xmm0
	vucomisd %xmm7,%xmm0
	jbe	9f
	vucomisd %xmm9,%xmm0
	jb	.Lzero
9:
.endm

.macro COPYF src
	.irp k,0,8,16,24,32
	vmovsd	\src+\k(%rbp),%xmm0
	vmovsd	%xmm0,OFF_F+\k(%rbp)
	.endr
.endm

.macro WEIGHTS d1,d2,d3
	vmulsd	\d1(%rip),%xmm5,%xmm5
	vmulsd	\d2(%rip),%xmm6,%xmm6
	vmulsd	\d3(%rip),%xmm7,%xmm7
	vaddsd	%xmm6,%xmm5,%xmm8
	vaddsd	%xmm7,%xmm8,%xmm8
	vdivsd	%xmm8,%xmm5,%xmm5
	vdivsd	%xmm8,%xmm6,%xmm6
	vdivsd	%xmm8,%xmm7,%xmm7
.endm

.macro MIX
	vmulsd	%xmm15,%xmm8,%xmm8
	vmovsd	.LK1(%rip),%xmm13
	vsubsd	%xmm15,%xmm13,%xmm13
	vmulsd	%xmm2,%xmm13,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
.endm

.macro CVEC ptr, slot
	vmovsd	(\ptr),%xmm2
	vmovsd	8(\ptr),%xmm3
	vmovsd	16(\ptr),%xmm4
	vmovsd	24(\ptr),%xmm5
	vmulsd	%xmm3,%xmm3,%xmm6
	vmulsd	%xmm4,%xmm4,%xmm7
	vaddsd	%xmm7,%xmm6,%xmm6
	vmulsd	%xmm5,%xmm5,%xmm7
	vaddsd	%xmm7,%xmm6,%xmm6
	vmulsd	.LK05(%rip),%xmm2,%xmm7
	vmulsd	%xmm6,%xmm7,%xmm7
	vaddsd	48(\ptr),%xmm7,%xmm7
	vmovsd	%xmm2,\slot(%rbp)
	vmulsd	%xmm3,%xmm2,%xmm3
	vmovsd	%xmm3,\slot+8(%rbp)
	vmulsd	%xmm4,%xmm2,%xmm4
	vmovsd	%xmm4,\slot+16(%rbp)
	vmulsd	%xmm5,%xmm2,%xmm5
	vmovsd	%xmm5,\slot+24(%rbp)
	vmovsd	%xmm7,\slot+32(%rbp)
.endm

spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$640,%rsp
	movq	%rsp,%rbp
	movq	%rdi,%r13
	movq	%rsi,%rbx
	movq	%rdx,%r14
	movq	%rcx,%r15
	vmovapd	%xmm0,%xmm9
	vmovapd	%xmm1,%xmm10
	vmovapd	%xmm2,%xmm11
	vmovapd	%xmm3,%xmm12
	vmovsd	.LMASK(%rip),%xmm14
	vmovsd	.LC13(%rip),%xmm0
	vdivsd	.LC12(%rip),%xmm0,%xmm0
	vmovsd	%xmm0,OFF_K1312(%rbp)
	vmovsd	.LK085(%rip),%xmm0
	vsubsd	.LK075(%rip),%xmm0,%xmm0
	vmovsd	%xmm0,OFF_KD1(%rbp)
	# prime: cell -1
	leaq	168(%rbx),%r9
	movq	%rbp,%r10
	leaq	56(%rbp),%r11
	call	.Lrecon
	xorl	%r12d,%r12d
	leaq	224(%rbx),%r9
.Lmain:
	leaq	112(%rbp),%r10
	leaq	56(%rbp),%r11
	call	.Lrecon

	# ---- Riemann flux ----
	vxorpd	%xmm7,%xmm7,%xmm7
	TCHK	0
	TCHK	56
	TCHK	32
	TCHK	88
	STATE	0, OFF_UL, OFF_FL, OFF_CL
	STATE	56, OFF_UR, OFF_FR, OFF_CR
	vmovsd	8(%rbp),%xmm0
	vmovsd	64(%rbp),%xmm1
	vsubsd	OFF_CL(%rbp),%xmm0,%xmm2
	vsubsd	OFF_CR(%rbp),%xmm1,%xmm3
	vminsd	%xmm3,%xmm2,%xmm2
	vaddsd	OFF_CL(%rbp),%xmm0,%xmm4
	vaddsd	OFF_CR(%rbp),%xmm1,%xmm5
	vmaxsd	%xmm5,%xmm4,%xmm4
	testq	%r15,%r15
	jz	.Lhllc
	movq	(%r14,%r12,8),%rax
	orq	8(%r14,%r12,8),%rax
	jz	.Lhllc
	# HLL
	vxorpd	%xmm7,%xmm7,%xmm7
	vucomisd %xmm7,%xmm2
	ja	.Lcopy_fl
	vucomisd %xmm7,%xmm4
	jb	.Lcopy_fr
	vmulsd	%xmm2,%xmm4,%xmm5
	vsubsd	%xmm2,%xmm4,%xmm6
	xorl	%eax,%eax
1:
	vmulsd	OFF_FL(%rbp,%rax),%xmm4,%xmm7
	vmulsd	OFF_FR(%rbp,%rax),%xmm2,%xmm3
	vsubsd	%xmm3,%xmm7,%xmm7
	vmovsd	OFF_UR(%rbp,%rax),%xmm3
	vsubsd	OFF_UL(%rbp,%rax),%xmm3,%xmm3
	vmulsd	%xmm5,%xmm3,%xmm3
	vaddsd	%xmm3,%xmm7,%xmm7
	vdivsd	%xmm6,%xmm7,%xmm7
	vmovsd	%xmm7,OFF_F(%rbp,%rax)
	addq	$8,%rax
	cmpq	$40,%rax
	jne	1b
	jmp	.Lvisc
.Lhllc:
	vxorpd	%xmm3,%xmm3,%xmm3
	vucomisd %xmm3,%xmm2
	jae	.Lcopy_fl
	vsubsd	%xmm1,%xmm4,%xmm5
	vsubsd	%xmm0,%xmm2,%xmm6
	vmovsd	OFF_FR(%rbp),%xmm7
	vmulsd	%xmm5,%xmm7,%xmm7
	vmovsd	OFF_FL(%rbp),%xmm3
	vmulsd	%xmm6,%xmm3,%xmm3
	vsubsd	%xmm3,%xmm7,%xmm7
	vaddsd	32(%rbp),%xmm7,%xmm7
	vsubsd	88(%rbp),%xmm7,%xmm7
	vmovsd	56(%rbp),%xmm8
	vmulsd	%xmm5,%xmm8,%xmm8
	vmovsd	0(%rbp),%xmm3
	vmulsd	%xmm6,%xmm3,%xmm3
	vsubsd	%xmm3,%xmm8,%xmm8
	vdivsd	%xmm8,%xmm7,%xmm7
	vsubsd	%xmm0,%xmm7,%xmm8
	vmulsd	%xmm8,%xmm3,%xmm8
	vaddsd	32(%rbp),%xmm8,%xmm8
	vxorpd	%xmm3,%xmm3,%xmm3
	vucomisd %xmm3,%xmm7
	jb	.Lnl
	xorl	%esi,%esi
	xorl	%edi,%edi
	vmovapd	%xmm2,%xmm13
	jmp	.Lcomp
.Lnl:
	vucomisd %xmm3,%xmm4
	jb	.Lcopy_fr
	movl	$56,%esi
	movl	$40,%edi
	vmovapd	%xmm4,%xmm13
.Lcomp:
	vmovsd	8(%rbp,%rsi),%xmm15
	vsubsd	%xmm7,%xmm13,%xmm5
	vsubsd	%xmm15,%xmm13,%xmm6
	vmovsd	0(%rbp,%rsi),%xmm0
	vmulsd	%xmm6,%xmm0,%xmm0
	vdivsd	%xmm5,%xmm0,%xmm0
	vmovsd	%xmm0,OFF_US(%rbp)
	vmulsd	%xmm7,%xmm0,%xmm0
	vmovsd	%xmm0,OFF_US+8(%rbp)
	vmovsd	OFF_UL+16(%rbp,%rdi),%xmm0
	vmulsd	%xmm6,%xmm0,%xmm0
	vdivsd	%xmm5,%xmm0,%xmm0
	vmovsd	%xmm0,OFF_US+16(%rbp)
	vmovsd	OFF_UL+24(%rbp,%rdi),%xmm0
	vmulsd	%xmm6,%xmm0,%xmm0
	vdivsd	%xmm5,%xmm0,%xmm0
	vmovsd	%xmm0,OFF_US+24(%rbp)
	vmovsd	OFF_UL+32(%rbp,%rdi),%xmm0
	vmulsd	%xmm6,%xmm0,%xmm0
	vdivsd	%xmm5,%xmm0,%xmm0
	vmulsd	%xmm7,%xmm8,%xmm1
	vmovsd	32(%rbp,%rsi),%xmm2
	vmulsd	%xmm15,%xmm2,%xmm2
	vsubsd	%xmm2,%xmm1,%xmm1
	vdivsd	%xmm5,%xmm1,%xmm1
	vaddsd	%xmm1,%xmm0,%xmm0
	vmovsd	%xmm0,OFF_US+32(%rbp)
	leaq	(%rbp,%rdi),%rdx
	xorl	%eax,%eax
2:
	vmovsd	OFF_US(%rbp,%rax),%xmm0
	vsubsd	OFF_UL(%rdx,%rax),%xmm0,%xmm0
	vmulsd	%xmm13,%xmm0,%xmm0
	vaddsd	OFF_FL(%rdx,%rax),%xmm0,%xmm0
	vmovsd	%xmm0,OFF_F(%rbp,%rax)
	addq	$8,%rax
	cmpq	$40,%rax
	jne	2b
	jmp	.Lvisc
.Lcopy_fl:
	COPYF	OFF_FL
	jmp	.Lvisc
.Lcopy_fr:
	COPYF	OFF_FR
	jmp	.Lvisc
.Lzero:
	vxorpd	%xmm0,%xmm0,%xmm0
	.irp k,0,8,16,24,32
	vmovsd	%xmm0,OFF_F+\k(%rbp)
	.endr
.Lvisc:
	vmovsd	8(%r9),%xmm0
	vmovsd	-48(%r9),%xmm1
	vsubsd	%xmm0,%xmm1,%xmm1
	vxorpd	%xmm2,%xmm2,%xmm2
	vmaxsd	%xmm2,%xmm1,%xmm1
	vmulsd	%xmm12,%xmm1,%xmm1
	leaq	-56(%r9),%rsi
	CVEC	%rsi, OFF_CA
	CVEC	%r9, OFF_CB
	xorl	%eax,%eax
3:
	vmovsd	OFF_CA(%rbp,%rax),%xmm2
	vsubsd	OFF_CB(%rbp,%rax),%xmm2,%xmm2
	vmulsd	%xmm1,%xmm2,%xmm2
	vaddsd	OFF_F(%rbp,%rax),%xmm2,%xmm2
	vmovsd	%xmm2,(%r8,%rax)
	addq	$8,%rax
	cmpq	$40,%rax
	jne	3b
	# shift curR -> prevR
	.irp k,0,8,16,24,32,40,48
	vmovsd	112+\k(%rbp),%xmm0
	vmovsd	%xmm0,\k(%rbp)
	.endr
	incq	%r12
	addq	$56,%r9
	addq	$40,%r8
	cmpq	%r13,%r12
	jle	.Lmain
	vzeroupper
	addq	$640,%rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

# flattening: r9 = cell ptr, result xmm15
.Lflat:
	vmovsd	.LK1(%rip),%xmm15
	leaq	-56(%r9),%rax
	movl	$3,%ecx
1:
	vmovsd	88(%rax),%xmm0
	vsubsd	-24(%rax),%xmm0,%xmm0
	vandpd	%xmm14,%xmm0,%xmm0
	vmovsd	144(%rax),%xmm1
	vsubsd	-80(%rax),%xmm1,%xmm1
	vandpd	%xmm14,%xmm1,%xmm1
	vmaxsd	.LK1e99(%rip),%xmm1,%xmm1
	vdivsd	%xmm1,%xmm0,%xmm1
	vmovsd	.LK085(%rip),%xmm2
	vsubsd	%xmm1,%xmm2,%xmm2
	vdivsd	OFF_KD1(%rbp),%xmm2,%xmm2
	vminsd	.LK1(%rip),%xmm2,%xmm2
	vxorpd	%xmm3,%xmm3,%xmm3
	vmaxsd	%xmm3,%xmm2,%xmm2
	vmovsd	40(%rax),%xmm3
	vmulsd	32(%rax),%xmm3,%xmm3
	vdivsd	%xmm3,%xmm0,%xmm0
	vmovsd	64(%rax),%xmm4
	vucomisd -48(%rax),%xmm4
	jae	2f
	vmovsd	.LK075(%rip),%xmm3
	vsubsd	%xmm0,%xmm3,%xmm3
	vdivsd	.LK05(%rip),%xmm3,%xmm3
	vminsd	.LK1(%rip),%xmm3,%xmm3
	vmaxsd	%xmm3,%xmm2,%xmm2
	vminsd	%xmm2,%xmm15,%xmm15
2:
	addq	$56,%rax
	decl	%ecx
	jnz	1b
	ret

# reconstruction: r9 = cell ptr, r10 = right out, r11 = left out
.Lrecon:
	call	.Lflat
	movq	%r9,%rax
	movl	$7,%ecx
.Lrk:
	vmovsd	-112(%rax),%xmm0
	vmovsd	-56(%rax),%xmm1
	vmovsd	(%rax),%xmm2
	vmovsd	56(%rax),%xmm3
	vmovsd	112(%rax),%xmm4
	# b1
	vaddsd	%xmm1,%xmm1,%xmm5
	vsubsd	%xmm5,%xmm0,%xmm5
	vaddsd	%xmm2,%xmm5,%xmm5
	vmulsd	%xmm5,%xmm5,%xmm5
	vmulsd	OFF_K1312(%rbp),%xmm5,%xmm5
	vmulsd	.LK4(%rip),%xmm1,%xmm8
	vsubsd	%xmm8,%xmm0,%xmm8
	vmulsd	.LK3(%rip),%xmm2,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vmulsd	%xmm8,%xmm8,%xmm8
	vmulsd	.LK025(%rip),%xmm8,%xmm8
	vaddsd	%xmm8,%xmm5,%xmm5
	# b2
	vaddsd	%xmm2,%xmm2,%xmm6
	vsubsd	%xmm6,%xmm1,%xmm6
	vaddsd	%xmm3,%xmm6,%xmm6
	vmulsd	%xmm6,%xmm6,%xmm6
	vmulsd	OFF_K1312(%rbp),%xmm6,%xmm6
	vsubsd	%xmm3,%xmm1,%xmm8
	vmulsd	%xmm8,%xmm8,%xmm8
	vmulsd	.LK025(%rip),%xmm8,%xmm8
	vaddsd	%xmm8,%xmm6,%xmm6
	# b3
	vaddsd	%xmm3,%xmm3,%xmm7
	vsubsd	%xmm7,%xmm2,%xmm7
	vaddsd	%xmm4,%xmm7,%xmm7
	vmulsd	%xmm7,%xmm7,%xmm7
	vmulsd	OFF_K1312(%rbp),%xmm7,%xmm7
	vmulsd	.LK3(%rip),%xmm2,%xmm8
	vmulsd	.LK4(%rip),%xmm3,%xmm13
	vsubsd	%xmm13,%xmm8,%xmm8
	vaddsd	%xmm4,%xmm8,%xmm8
	vmulsd	%xmm8,%xmm8,%xmm8
	vmulsd	.LK025(%rip),%xmm8,%xmm8
	vaddsd	%xmm8,%xmm7,%xmm7
	# tau, c
	vsubsd	%xmm7,%xmm5,%xmm8
	vandpd	%xmm14,%xmm8,%xmm8
	vaddsd	.LK1e36(%rip),%xmm5,%xmm5
	vdivsd	%xmm5,%xmm8,%xmm5
	vaddsd	.LK1(%rip),%xmm5,%xmm5
	vaddsd	.LK1e36(%rip),%xmm6,%xmm6
	vdivsd	%xmm6,%xmm8,%xmm6
	vaddsd	.LK1(%rip),%xmm6,%xmm6
	vaddsd	.LK1e36(%rip),%xmm7,%xmm7
	vdivsd	%xmm7,%xmm8,%xmm7
	vaddsd	.LK1(%rip),%xmm7,%xmm7
	vmovsd	%xmm5,OFF_C1(%rbp)
	vmovsd	%xmm6,OFF_C2(%rbp)
	vmovsd	%xmm7,OFF_C3(%rbp)
	# right
	WEIGHTS	.LK01,.LK06,.LK03
	vaddsd	%xmm0,%xmm0,%xmm8
	vmulsd	.LK7(%rip),%xmm1,%xmm13
	vsubsd	%xmm13,%xmm8,%xmm8
	vmulsd	.LK11(%rip),%xmm2,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vmulsd	%xmm5,%xmm8,%xmm8
	vmulsd	.LK5(%rip),%xmm2,%xmm13
	vsubsd	%xmm1,%xmm13,%xmm13
	vaddsd	%xmm3,%xmm3,%xmm5
	vaddsd	%xmm5,%xmm13,%xmm13
	vmulsd	%xmm6,%xmm13,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vaddsd	%xmm2,%xmm2,%xmm13
	vmulsd	.LK5(%rip),%xmm3,%xmm5
	vaddsd	%xmm5,%xmm13,%xmm13
	vsubsd	%xmm4,%xmm13,%xmm13
	vmulsd	%xmm7,%xmm13,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vdivsd	.LK6(%rip),%xmm8,%xmm8
	MIX
	vmovsd	%xmm8,(%r10)
	# left
	vmovsd	OFF_C1(%rbp),%xmm5
	vmovsd	OFF_C2(%rbp),%xmm6
	vmovsd	OFF_C3(%rbp),%xmm7
	WEIGHTS	.LK03,.LK06,.LK01
	vmulsd	.LK5(%rip),%xmm1,%xmm8
	vsubsd	%xmm0,%xmm8,%xmm8
	vaddsd	%xmm2,%xmm2,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vmulsd	%xmm5,%xmm8,%xmm8
	vaddsd	%xmm1,%xmm1,%xmm13
	vmulsd	.LK5(%rip),%xmm2,%xmm5
	vaddsd	%xmm5,%xmm13,%xmm13
	vsubsd	%xmm3,%xmm13,%xmm13
	vmulsd	%xmm6,%xmm13,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vmulsd	.LK11(%rip),%xmm2,%xmm13
	vmulsd	.LK7(%rip),%xmm3,%xmm5
	vsubsd	%xmm5,%xmm13,%xmm13
	vaddsd	%xmm4,%xmm4,%xmm5
	vaddsd	%xmm5,%xmm13,%xmm13
	vmulsd	%xmm7,%xmm13,%xmm13
	vaddsd	%xmm13,%xmm8,%xmm8
	vdivsd	.LK6(%rip),%xmm8,%xmm8
	MIX
	# monotonicity check
	vmovsd	(%r10),%xmm5
	vsubsd	%xmm2,%xmm5,%xmm6
	vsubsd	%xmm8,%xmm2,%xmm7
	vmulsd	%xmm7,%xmm6,%xmm6
	vxorpd	%xmm13,%xmm13,%xmm13
	vucomisd %xmm13,%xmm6
	ja	5f
	vmovsd	%xmm2,(%r10)
	vmovapd	%xmm2,%xmm8
5:
	vmovsd	%xmm8,(%r11)
	addq	$8,%rax
	addq	$8,%r10
	addq	$8,%r11
	decl	%ecx
	jnz	.Lrk
	# floors
	vmovsd	-56(%r10),%xmm0
	vmaxsd	%xmm10,%xmm0,%xmm0
	vmovsd	%xmm0,-56(%r10)
	vmovsd	-24(%r10),%xmm0
	vmaxsd	%xmm11,%xmm0,%xmm0
	vmovsd	%xmm0,-24(%r10)
	vmovsd	-56(%r11),%xmm0
	vmaxsd	%xmm10,%xmm0,%xmm0
	vmovsd	%xmm0,-56(%r11)
	vmovsd	-24(%r11),%xmm0
	vmaxsd	%xmm11,%xmm0,%xmm0
	vmovsd	%xmm0,-24(%r11)
	ret

	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.p2align 3
.LK1:	.double 1.0
.LK05:	.double 0.5
.LK025:	.double 0.25
.LK3:	.double 3.0
.LK4:	.double 4.0
.LK5:	.double 5.0
.LK6:	.double 6.0
.LK7:	.double 7.0
.LK11:	.double 11.0
.LK01:	.double 0.1
.LK06:	.double 0.6
.LK03:	.double 0.3
.LK085:	.double 0.85
.LK075:	.double 0.75
.LK1e99:	.double 1e-99
.LK1e36:	.double 1e-36
.LC13:	.double 13.0
.LC12:	.double 12.0
.LMASK:	.quad 0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
