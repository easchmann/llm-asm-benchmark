	.file	"spark_faceflux.S"
	.text

# ---- stack frame layout (offsets from %rsp) ----
	.equ PB,   0        # plus state of current cell (7)
	.equ MB,   64       # minus state of current cell (7)
	.equ LB,   128      # plus state of previous cell (7)
	.equ FLAT, 192
	.equ TINY, 200
	.equ SDENS,208
	.equ SPRES,216
	.equ CVIS, 224
	.equ FLo,  240
	.equ FRo,  280
	.equ ULo,  320
	.equ URo,  360
	.equ cLo,  400
	.equ cRo,  408
	.equ SLo,  416
	.equ SRo,  424
	.equ QS,   432
	.equ PST,  440
	.equ FRES, 448

# ---- flattening coefficient of one cell (ptr = cell j), result in \out ----
.macro FTILDE ptr, out
	vmovsd 88(\ptr),%xmm8
	vsubsd -24(\ptr),%xmm8,%xmm8
	vandpd absmask(%rip),%xmm8,%xmm8
	vmovsd 144(\ptr),%xmm9
	vsubsd -80(\ptr),%xmm9,%xmm9
	vandpd absmask(%rip),%xmm9,%xmm9
	vmaxsd c_eta(%rip),%xmm9,%xmm9
	vdivsd %xmm9,%xmm8,%xmm9
	vmovsd c_085(%rip),%xmm10
	vsubsd %xmm9,%xmm10,%xmm10
	vmovsd c_085(%rip),%xmm11
	vsubsd c_075(%rip),%xmm11,%xmm11
	vdivsd %xmm11,%xmm10,%xmm10
	vminsd c_one(%rip),%xmm10,%xmm10
	vmaxsd c_zero(%rip),%xmm10,%xmm10
	vmovsd 40(\ptr),%xmm11
	vmulsd 32(\ptr),%xmm11,%xmm11
	vdivsd %xmm11,%xmm8,%xmm8
	vmovsd c_075(%rip),%xmm11
	vsubsd %xmm8,%xmm11,%xmm11
	vmovsd c_075(%rip),%xmm12
	vsubsd c_025(%rip),%xmm12,%xmm12
	vdivsd %xmm12,%xmm11,%xmm11
	vminsd c_one(%rip),%xmm11,%xmm11
	vmaxsd %xmm11,%xmm10,%xmm10
	vmovsd 64(\ptr),%xmm11
	vmovsd -48(\ptr),%xmm12
	vcmpltsd %xmm12,%xmm11,%xmm13
	vmovsd c_one(%rip),%xmm12
	vblendvpd %xmm13,%xmm10,%xmm12,\out
.endm

# ---- 3-term polynomial into xmm8 (temp xmm7) ----
.macro PK ka,xa,kb,xb,kc,xc
	vmovsd \ka(%rip),%xmm8
	vmulsd \xa,%xmm8,%xmm8
	vmovsd \kb(%rip),%xmm7
	vmulsd \xb,%xmm7,%xmm7
	vaddsd %xmm7,%xmm8,%xmm8
	vmovsd \kc(%rip),%xmm7
	vmulsd \xc,%xmm7,%xmm7
	vaddsd %xmm7,%xmm8,%xmm8
.endm

.macro SIDE out,g1,g2,g3,a1,a2,a3,b1,b2,b3,c1,c2,c3
	PK \a1,%xmm0,\a2,%xmm1,\a3,%xmm2
	vmovsd \g1(%rip),%xmm13
	vmulsd %xmm10,%xmm13,%xmm13
	vmulsd %xmm13,%xmm8,%xmm9
	PK \b1,%xmm1,\b2,%xmm2,\b3,%xmm3
	vmovsd \g2(%rip),%xmm14
	vmulsd %xmm11,%xmm14,%xmm14
	vaddsd %xmm14,%xmm13,%xmm13
	vmulsd %xmm14,%xmm8,%xmm8
	vaddsd %xmm8,%xmm9,%xmm9
	PK \c1,%xmm2,\c2,%xmm3,\c3,%xmm4
	vmovsd \g3(%rip),%xmm14
	vmulsd %xmm12,%xmm14,%xmm14
	vaddsd %xmm14,%xmm13,%xmm13
	vmulsd %xmm14,%xmm8,%xmm8
	vaddsd %xmm8,%xmm9,%xmm9
	vdivsd %xmm13,%xmm9,\out
.endm

.macro FLATTEN r
	vmovsd FLAT(%rsp),%xmm14
	vmulsd \r,%xmm14,\r
	vmovsd c_one(%rip),%xmm15
	vsubsd FLAT(%rsp),%xmm15,%xmm15
	vmulsd %xmm2,%xmm15,%xmm15
	vaddsd %xmm15,\r,\r
.endm

# ---- per-side flux/conserved/sound speed ----
.macro RSIDE b, fo, uo, co
	vmovsd \b+0(%rsp),%xmm0
	vmovsd \b+8(%rsp),%xmm1
	vmovsd \b+16(%rsp),%xmm2
	vmovsd \b+24(%rsp),%xmm3
	vmovsd \b+32(%rsp),%xmm4
	vmovsd \b+40(%rsp),%xmm5
	vmovsd \b+48(%rsp),%xmm6
	vmulsd %xmm4,%xmm5,%xmm7
	vdivsd %xmm0,%xmm7,%xmm7
	vsqrtsd %xmm7,%xmm7,%xmm7
	vmovsd %xmm7,\co(%rsp)
	vmulsd %xmm1,%xmm0,%xmm8
	vmovsd %xmm0,\uo+0(%rsp)
	vmovsd %xmm8,\uo+8(%rsp)
	vmulsd %xmm2,%xmm0,%xmm9
	vmovsd %xmm9,\uo+16(%rsp)
	vmulsd %xmm3,%xmm0,%xmm10
	vmovsd %xmm10,\uo+24(%rsp)
	vmulsd %xmm1,%xmm1,%xmm11
	vmulsd %xmm2,%xmm2,%xmm12
	vaddsd %xmm12,%xmm11,%xmm11
	vmulsd %xmm3,%xmm3,%xmm12
	vaddsd %xmm12,%xmm11,%xmm11
	vmulsd c_half(%rip),%xmm0,%xmm12
	vmulsd %xmm11,%xmm12,%xmm12
	vaddsd %xmm6,%xmm12,%xmm12
	vmovsd %xmm12,\uo+32(%rsp)
	vmovsd %xmm8,\fo+0(%rsp)
	vmulsd %xmm1,%xmm8,%xmm13
	vaddsd %xmm4,%xmm13,%xmm13
	vmovsd %xmm13,\fo+8(%rsp)
	vmulsd %xmm2,%xmm8,%xmm13
	vmovsd %xmm13,\fo+16(%rsp)
	vmulsd %xmm3,%xmm8,%xmm13
	vmovsd %xmm13,\fo+24(%rsp)
	vaddsd %xmm4,%xmm12,%xmm13
	vmulsd %xmm1,%xmm13,%xmm13
	vmovsd %xmm13,\fo+32(%rsp)
.endm

# ---- HLLC star flux into FRES ----
.macro STAR b, so, fo, uo
	vmovsd \so(%rsp),%xmm0
	vmovsd \b+0(%rsp),%xmm1
	vmovsd \b+8(%rsp),%xmm2
	vmovsd \b+32(%rsp),%xmm3
	vmovsd QS(%rsp),%xmm4
	vsubsd %xmm2,%xmm0,%xmm5
	vsubsd %xmm4,%xmm0,%xmm6
	vmulsd %xmm5,%xmm1,%xmm7
	vdivsd %xmm6,%xmm7,%xmm7
	vmulsd %xmm4,%xmm7,%xmm8
	vmovsd \uo+16(%rsp),%xmm9
	vmulsd %xmm5,%xmm9,%xmm9
	vdivsd %xmm6,%xmm9,%xmm9
	vmovsd \uo+24(%rsp),%xmm10
	vmulsd %xmm5,%xmm10,%xmm10
	vdivsd %xmm6,%xmm10,%xmm10
	vmovsd \uo+32(%rsp),%xmm11
	vmulsd %xmm5,%xmm11,%xmm11
	vmovsd PST(%rsp),%xmm12
	vmulsd %xmm4,%xmm12,%xmm12
	vaddsd %xmm12,%xmm11,%xmm11
	vmulsd %xmm2,%xmm3,%xmm12
	vsubsd %xmm12,%xmm11,%xmm11
	vdivsd %xmm6,%xmm11,%xmm11
	vsubsd \uo+0(%rsp),%xmm7,%xmm7
	vmulsd %xmm0,%xmm7,%xmm7
	vaddsd \fo+0(%rsp),%xmm7,%xmm7
	vmovsd %xmm7,FRES+0(%rsp)
	vsubsd \uo+8(%rsp),%xmm8,%xmm8
	vmulsd %xmm0,%xmm8,%xmm8
	vaddsd \fo+8(%rsp),%xmm8,%xmm8
	vmovsd %xmm8,FRES+8(%rsp)
	vsubsd \uo+16(%rsp),%xmm9,%xmm9
	vmulsd %xmm0,%xmm9,%xmm9
	vaddsd \fo+16(%rsp),%xmm9,%xmm9
	vmovsd %xmm9,FRES+16(%rsp)
	vsubsd \uo+24(%rsp),%xmm10,%xmm10
	vmulsd %xmm0,%xmm10,%xmm10
	vaddsd \fo+24(%rsp),%xmm10,%xmm10
	vmovsd %xmm10,FRES+24(%rsp)
	vsubsd \uo+32(%rsp),%xmm11,%xmm11
	vmulsd %xmm0,%xmm11,%xmm11
	vaddsd \fo+32(%rsp),%xmm11,%xmm11
	vmovsd %xmm11,FRES+32(%rsp)
.endm

.macro COPY5 s, d
	vmovsd \s+0(%rsp),%xmm0
	vmovsd %xmm0,\d+0(%rsp)
	vmovsd \s+8(%rsp),%xmm0
	vmovsd %xmm0,\d+8(%rsp)
	vmovsd \s+16(%rsp),%xmm0
	vmovsd %xmm0,\d+16(%rsp)
	vmovsd \s+24(%rsp),%xmm0
	vmovsd %xmm0,\d+24(%rsp)
	vmovsd \s+32(%rsp),%xmm0
	vmovsd %xmm0,\d+32(%rsp)
.endm

# ---- viscosity conserved vector of a cell ----
.macro WC p,o0,o1,o2,o3,o4
	vmovsd (\p),\o0
	vmovsd 8(\p),%xmm10
	vmovsd 16(\p),%xmm11
	vmovsd 24(\p),%xmm12
	vmulsd \o0,%xmm10,\o1
	vmulsd \o0,%xmm11,\o2
	vmulsd \o0,%xmm12,\o3
	vmulsd %xmm10,%xmm10,%xmm10
	vmulsd %xmm11,%xmm11,%xmm11
	vaddsd %xmm11,%xmm10,%xmm10
	vmulsd %xmm12,%xmm12,%xmm12
	vaddsd %xmm12,%xmm10,%xmm10
	vmulsd c_half(%rip),\o0,\o4
	vmulsd %xmm10,\o4,\o4
	vaddsd 48(\p),\o4,\o4
.endm

.macro VISCI i, a, b
	vsubsd \b,\a,\a
	vmulsd %xmm13,\a,\a
	vaddsd FRES+\i(%rsp),\a,\a
	vmovsd \a,\i(%r13)
.endm

	.globl spark_faceflux
	.type spark_faceflux,@function
spark_faceflux:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $488,%rsp
	vmovsd %xmm0,TINY(%rsp)
	vmovsd %xmm1,SDENS(%rsp)
	vmovsd %xmm2,SPRES(%rsp)
	vmovsd %xmm3,CVIS(%rsp)
	movq %rdi,%rbp
	leaq 168(%rsi),%r12
	leaq -40(%r8),%r13
	movq %rdx,%r14
	movq %rcx,%r15
	movq $-1,%rbx

.Lloop:
	# ---- flattening ----
	leaq -56(%r12),%rdx
	FTILDE %rdx,%xmm4
	FTILDE %r12,%xmm5
	leaq 56(%r12),%rdx
	FTILDE %rdx,%xmm6
	vminsd %xmm5,%xmm4,%xmm4
	vminsd %xmm6,%xmm4,%xmm4
	vmovsd %xmm4,FLAT(%rsp)

	# ---- reconstruction of 7 variables ----
	xorl %eax,%eax
2:
	vmovsd -112(%r12,%rax),%xmm0
	vmovsd -56(%r12,%rax),%xmm1
	vmovsd (%r12,%rax),%xmm2
	vmovsd 56(%r12,%rax),%xmm3
	vmovsd 112(%r12,%rax),%xmm4
	# beta1 -> xmm5
	vmovsd c_2(%rip),%xmm5
	vmulsd %xmm1,%xmm5,%xmm5
	vsubsd %xmm5,%xmm0,%xmm5
	vaddsd %xmm2,%xmm5,%xmm5
	vmulsd %xmm5,%xmm5,%xmm5
	vmulsd c_1312(%rip),%xmm5,%xmm5
	vmovsd c_4(%rip),%xmm6
	vmulsd %xmm1,%xmm6,%xmm6
	vsubsd %xmm6,%xmm0,%xmm6
	vmovsd c_3(%rip),%xmm7
	vmulsd %xmm2,%xmm7,%xmm7
	vaddsd %xmm7,%xmm6,%xmm6
	vmulsd %xmm6,%xmm6,%xmm6
	vmulsd c_14(%rip),%xmm6,%xmm6
	vaddsd %xmm6,%xmm5,%xmm5
	# beta2 -> xmm6
	vmovsd c_2(%rip),%xmm6
	vmulsd %xmm2,%xmm6,%xmm6
	vsubsd %xmm6,%xmm1,%xmm6
	vaddsd %xmm3,%xmm6,%xmm6
	vmulsd %xmm6,%xmm6,%xmm6
	vmulsd c_1312(%rip),%xmm6,%xmm6
	vsubsd %xmm3,%xmm1,%xmm7
	vmulsd %xmm7,%xmm7,%xmm7
	vmulsd c_14(%rip),%xmm7,%xmm7
	vaddsd %xmm7,%xmm6,%xmm6
	# beta3 -> xmm7
	vmovsd c_2(%rip),%xmm7
	vmulsd %xmm3,%xmm7,%xmm7
	vsubsd %xmm7,%xmm2,%xmm7
	vaddsd %xmm4,%xmm7,%xmm7
	vmulsd %xmm7,%xmm7,%xmm7
	vmulsd c_1312(%rip),%xmm7,%xmm7
	vmovsd c_3(%rip),%xmm8
	vmulsd %xmm2,%xmm8,%xmm8
	vmovsd c_4(%rip),%xmm9
	vmulsd %xmm3,%xmm9,%xmm9
	vsubsd %xmm9,%xmm8,%xmm8
	vaddsd %xmm4,%xmm8,%xmm8
	vmulsd %xmm8,%xmm8,%xmm8
	vmulsd c_14(%rip),%xmm8,%xmm8
	vaddsd %xmm8,%xmm7,%xmm7
	# tau5
	vsubsd %xmm7,%xmm5,%xmm8
	vandpd absmask(%rip),%xmm8,%xmm8
	vmovsd c_eps36(%rip),%xmm9
	vaddsd %xmm9,%xmm5,%xmm10
	vdivsd %xmm10,%xmm8,%xmm10
	vaddsd c_one(%rip),%xmm10,%xmm10
	vaddsd %xmm9,%xmm6,%xmm11
	vdivsd %xmm11,%xmm8,%xmm11
	vaddsd c_one(%rip),%xmm11,%xmm11
	vaddsd %xmm9,%xmm7,%xmm12
	vdivsd %xmm12,%xmm8,%xmm12
	vaddsd c_one(%rip),%xmm12,%xmm12
	SIDE %xmm5, gp1,gp2,gp3, k_3,k_n76,k_116, k_n16,k_56,k_3, k_3,k_56,k_n16
	SIDE %xmm6, gm1,gm2,gm3, k_n16,k_56,k_3, k_3,k_56,k_n16, k_116,k_n76,k_3
	FLATTEN %xmm5
	FLATTEN %xmm6
	vsubsd %xmm2,%xmm5,%xmm8
	vsubsd %xmm6,%xmm2,%xmm9
	vmulsd %xmm9,%xmm8,%xmm8
	vcmplesd c_zero(%rip),%xmm8,%xmm8
	vblendvpd %xmm8,%xmm2,%xmm5,%xmm5
	vblendvpd %xmm8,%xmm2,%xmm6,%xmm6
	vmovsd %xmm5,PB(%rsp,%rax)
	vmovsd %xmm6,MB(%rsp,%rax)
	addq $8,%rax
	cmpq $56,%rax
	jb 2b

	testq %rbx,%rbx
	js .Lnext

	# ---- clamp face states ----
	vmovsd SDENS(%rsp),%xmm14
	vmovsd SPRES(%rsp),%xmm15
	vmovsd LB+0(%rsp),%xmm0
	vmaxsd %xmm14,%xmm0,%xmm0
	vmovsd %xmm0,LB+0(%rsp)
	vmovsd LB+32(%rsp),%xmm0
	vmaxsd %xmm15,%xmm0,%xmm0
	vmovsd %xmm0,LB+32(%rsp)
	vmovsd MB+0(%rsp),%xmm0
	vmaxsd %xmm14,%xmm0,%xmm0
	vmovsd %xmm0,MB+0(%rsp)
	vmovsd MB+32(%rsp),%xmm0
	vmaxsd %xmm15,%xmm0,%xmm0
	vmovsd %xmm0,MB+32(%rsp)

	# ---- tiny check ----
	vmovsd TINY(%rsp),%xmm7
	vmovsd LB+0(%rsp),%xmm0
	vcmpltsd %xmm7,%xmm0,%xmm0
	vmovsd LB+32(%rsp),%xmm1
	vcmpltsd %xmm7,%xmm1,%xmm1
	vmovsd MB+0(%rsp),%xmm2
	vcmpltsd %xmm7,%xmm2,%xmm2
	vmovsd MB+32(%rsp),%xmm3
	vcmpltsd %xmm7,%xmm3,%xmm3
	vorpd %xmm1,%xmm0,%xmm0
	vorpd %xmm3,%xmm2,%xmm2
	vorpd %xmm2,%xmm0,%xmm0
	vmovmskpd %xmm0,%eax
	testl $1,%eax
	jnz .Lzero

	RSIDE LB, FLo, ULo, cLo
	RSIDE MB, FRo, URo, cRo

	# wave speeds
	vmovsd LB+8(%rsp),%xmm0
	vmovsd MB+8(%rsp),%xmm1
	vmovsd cLo(%rsp),%xmm2
	vmovsd cRo(%rsp),%xmm3
	vsubsd %xmm2,%xmm0,%xmm4
	vsubsd %xmm3,%xmm1,%xmm5
	vminsd %xmm5,%xmm4,%xmm4
	vaddsd %xmm2,%xmm0,%xmm6
	vaddsd %xmm3,%xmm1,%xmm7
	vmaxsd %xmm7,%xmm6,%xmm6
	vmovsd %xmm4,SLo(%rsp)
	vmovsd %xmm6,SRo(%rsp)

	testq %r15,%r15
	jz .Lhllc
	movq -8(%r14),%rax
	orq (%r14),%rax
	jz .Lhllc

	# ---- HLL ----
	vucomisd c_zero(%rip),%xmm4
	ja .LcopyFL
	vmovsd c_zero(%rip),%xmm0
	vucomisd %xmm6,%xmm0
	ja .LcopyFR
	vmulsd %xmm4,%xmm6,%xmm7
	vsubsd %xmm4,%xmm6,%xmm8
	xorl %eax,%eax
3:
	vmovsd FLo(%rsp,%rax),%xmm0
	vmulsd %xmm6,%xmm0,%xmm0
	vmovsd FRo(%rsp,%rax),%xmm1
	vmulsd %xmm4,%xmm1,%xmm1
	vsubsd %xmm1,%xmm0,%xmm0
	vmovsd URo(%rsp,%rax),%xmm1
	vsubsd ULo(%rsp,%rax),%xmm1,%xmm1
	vmulsd %xmm7,%xmm1,%xmm1
	vaddsd %xmm1,%xmm0,%xmm0
	vdivsd %xmm8,%xmm0,%xmm0
	vmovsd %xmm0,FRES(%rsp,%rax)
	addq $8,%rax
	cmpq $40,%rax
	jb 3b
	jmp .Lvisc

.Lhllc:
	vmovsd LB+0(%rsp),%xmm0
	vmovsd LB+8(%rsp),%xmm1
	vmovsd LB+32(%rsp),%xmm2
	vmovsd MB+0(%rsp),%xmm3
	vmovsd MB+8(%rsp),%xmm4
	vmovsd MB+32(%rsp),%xmm5
	vmovsd SLo(%rsp),%xmm6
	vmovsd SRo(%rsp),%xmm7
	vsubsd %xmm1,%xmm6,%xmm8
	vsubsd %xmm4,%xmm7,%xmm9
	vmulsd %xmm4,%xmm3,%xmm10
	vmulsd %xmm9,%xmm10,%xmm10
	vmulsd %xmm1,%xmm0,%xmm11
	vmulsd %xmm8,%xmm11,%xmm11
	vsubsd %xmm11,%xmm10,%xmm10
	vaddsd %xmm2,%xmm10,%xmm10
	vsubsd %xmm5,%xmm10,%xmm10
	vmulsd %xmm9,%xmm3,%xmm12
	vmulsd %xmm8,%xmm0,%xmm13
	vsubsd %xmm13,%xmm12,%xmm12
	vdivsd %xmm12,%xmm10,%xmm10
	vmovsd %xmm10,QS(%rsp)
	vsubsd %xmm1,%xmm10,%xmm11
	vmulsd %xmm11,%xmm13,%xmm13
	vaddsd %xmm2,%xmm13,%xmm13
	vmovsd %xmm13,PST(%rsp)
	vucomisd c_zero(%rip),%xmm6
	jae .LcopyFL
	vucomisd c_zero(%rip),%xmm10
	jb .Lqneg
	STAR LB, SLo, FLo, ULo
	jmp .Lvisc
.Lqneg:
	vucomisd c_zero(%rip),%xmm7
	jb .LcopyFR
	STAR MB, SRo, FRo, URo
	jmp .Lvisc

.LcopyFL:
	COPY5 FLo, FRES
	jmp .Lvisc
.LcopyFR:
	COPY5 FRo, FRES
	jmp .Lvisc

.Lzero:
	vxorpd %xmm0,%xmm0,%xmm0
	vmovsd %xmm0,FRES+0(%rsp)
	vmovsd %xmm0,FRES+8(%rsp)
	vmovsd %xmm0,FRES+16(%rsp)
	vmovsd %xmm0,FRES+24(%rsp)
	vmovsd %xmm0,FRES+32(%rsp)

.Lvisc:
	leaq -56(%r12),%rdx
	WC %rdx,%xmm0,%xmm1,%xmm2,%xmm3,%xmm4
	WC %r12,%xmm5,%xmm6,%xmm7,%xmm8,%xmm9
	vmovsd -48(%r12),%xmm13
	vsubsd 8(%r12),%xmm13,%xmm13
	vmaxsd c_zero(%rip),%xmm13,%xmm13
	vmulsd CVIS(%rsp),%xmm13,%xmm13
	VISCI 0, %xmm0, %xmm5
	VISCI 8, %xmm1, %xmm6
	VISCI 16, %xmm2, %xmm7
	VISCI 24, %xmm3, %xmm8
	VISCI 32, %xmm4, %xmm9

.Lnext:
	vmovdqu PB(%rsp),%ymm0
	vmovdqu %ymm0,LB(%rsp)
	vmovdqu PB+24(%rsp),%ymm0
	vmovdqu %ymm0,LB+24(%rsp)
	addq $56,%r12
	addq $40,%r13
	addq $8,%r14
	incq %rbx
	cmpq %rbp,%rbx
	jle .Lloop

	vzeroupper
	addq $488,%rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size spark_faceflux,.-spark_faceflux

	.section .rodata
	.balign 16
absmask:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
c_one:	.double 1.0
c_zero:	.double 0.0
c_half:	.double 0.5
c_2:	.double 2.0
c_3:	.double 3.0
c_4:	.double 4.0
c_14:	.double 0.25
c_1312:	.double 1.08333333333333333333
c_eps36:.double 1e-36
c_eta:	.double 1e-99
c_085:	.double 0.85
c_075:	.double 0.75
c_025:	.double 0.25
k_3:	.double 0.33333333333333333333
k_n76:	.double -1.16666666666666666667
k_116:	.double 1.83333333333333333333
k_n16:	.double -0.16666666666666666667
k_56:	.double 0.83333333333333333333
gp1:	.double 0.1
gp2:	.double 0.6
gp3:	.double 0.3
gm1:	.double 0.3
gm2:	.double 0.6
gm3:	.double 0.1

	.section .note.GNU-stack,"",@progbits
