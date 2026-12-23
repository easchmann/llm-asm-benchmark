	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

	.equ O_VL, 0
	.equ O_VR, 56
	.equ O_TINY, 112
	.equ O_SMALLD, 120
	.equ O_SMALLP, 128
	.equ O_CV, 136
	.equ O_FL, 144
	.equ O_FR, 184
	.equ O_UL, 224
	.equ O_UR, 264
	.equ O_FO, 304
	.equ FRAME, 376

/* SIDE: reads primitive state at \vo, writes U to \uo and F to \fo */
.macro SIDE vo, fo, uo
	vmovsd \vo+0(%rsp), %xmm0
	vmovsd \vo+8(%rsp), %xmm1
	vmovsd \vo+16(%rsp), %xmm2
	vmovsd \vo+24(%rsp), %xmm3
	vmovsd \vo+32(%rsp), %xmm4
	vmovsd \vo+48(%rsp), %xmm6
	vmulsd %xmm1, %xmm1, %xmm7
	vmulsd %xmm2, %xmm2, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd %xmm3, %xmm3, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd %xmm0, %xmm7, %xmm7
	vmulsd HALF(%rip), %xmm7, %xmm7
	vaddsd %xmm6, %xmm7, %xmm7
	vmulsd %xmm1, %xmm0, %xmm8
	vmulsd %xmm2, %xmm0, %xmm9
	vmulsd %xmm3, %xmm0, %xmm10
	vmovsd %xmm0, \uo+0(%rsp)
	vmovsd %xmm8, \uo+8(%rsp)
	vmovsd %xmm9, \uo+16(%rsp)
	vmovsd %xmm10, \uo+24(%rsp)
	vmovsd %xmm7, \uo+32(%rsp)
	vmovsd %xmm8, \fo+0(%rsp)
	vmulsd %xmm1, %xmm8, %xmm11
	vaddsd %xmm4, %xmm11, %xmm11
	vmovsd %xmm11, \fo+8(%rsp)
	vmulsd %xmm1, %xmm9, %xmm11
	vmovsd %xmm11, \fo+16(%rsp)
	vmulsd %xmm1, %xmm10, %xmm11
	vmovsd %xmm11, \fo+24(%rsp)
	vaddsd %xmm4, %xmm7, %xmm11
	vmulsd %xmm1, %xmm11, %xmm11
	vmovsd %xmm11, \fo+32(%rsp)
.endm

/* WCELL: conserved vector of raw cell at \reg into \uo */
.macro WCELL reg, uo
	vmovsd 0(\reg), %xmm0
	vmovsd 8(\reg), %xmm1
	vmovsd 16(\reg), %xmm2
	vmovsd 24(\reg), %xmm3
	vmovsd 48(\reg), %xmm6
	vmulsd %xmm1, %xmm1, %xmm7
	vmulsd %xmm2, %xmm2, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd %xmm3, %xmm3, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd %xmm0, %xmm7, %xmm7
	vmulsd HALF(%rip), %xmm7, %xmm7
	vaddsd %xmm6, %xmm7, %xmm7
	vmulsd %xmm1, %xmm0, %xmm8
	vmulsd %xmm2, %xmm0, %xmm9
	vmulsd %xmm3, %xmm0, %xmm10
	vmovsd %xmm0, \uo+0(%rsp)
	vmovsd %xmm8, \uo+8(%rsp)
	vmovsd %xmm9, \uo+16(%rsp)
	vmovsd %xmm10, \uo+24(%rsp)
	vmovsd %xmm7, \uo+32(%rsp)
.endm

/* STARFLUX: S in xmm15, q* in xmm12, p* in xmm13 */
.macro STARFLUX vo, fo, uo
	vmovsd \vo+0(%rsp), %xmm0
	vmovsd \vo+8(%rsp), %xmm1
	vsubsd %xmm1, %xmm15, %xmm2
	vsubsd %xmm12, %xmm15, %xmm3
	vmulsd %xmm2, %xmm0, %xmm5
	vdivsd %xmm3, %xmm5, %xmm5
	vmovsd \uo+32(%rsp), %xmm6
	vmulsd %xmm2, %xmm6, %xmm6
	vmulsd %xmm12, %xmm13, %xmm7
	vaddsd %xmm7, %xmm6, %xmm6
	vmovsd \vo+32(%rsp), %xmm7
	vmulsd %xmm1, %xmm7, %xmm7
	vsubsd %xmm7, %xmm6, %xmm6
	vdivsd %xmm3, %xmm6, %xmm6
	vsubsd \uo+0(%rsp), %xmm5, %xmm8
	vmulsd %xmm15, %xmm8, %xmm8
	vaddsd \fo+0(%rsp), %xmm8, %xmm8
	vmovsd %xmm8, O_FO+0(%rsp)
	vmulsd %xmm12, %xmm5, %xmm8
	vsubsd \uo+8(%rsp), %xmm8, %xmm8
	vmulsd %xmm15, %xmm8, %xmm8
	vaddsd \fo+8(%rsp), %xmm8, %xmm8
	vmovsd %xmm8, O_FO+8(%rsp)
	vmovsd \vo+16(%rsp), %xmm9
	vmulsd %xmm5, %xmm9, %xmm8
	vsubsd \uo+16(%rsp), %xmm8, %xmm8
	vmulsd %xmm15, %xmm8, %xmm8
	vaddsd \fo+16(%rsp), %xmm8, %xmm8
	vmovsd %xmm8, O_FO+16(%rsp)
	vmovsd \vo+24(%rsp), %xmm9
	vmulsd %xmm5, %xmm9, %xmm8
	vsubsd \uo+24(%rsp), %xmm8, %xmm8
	vmulsd %xmm15, %xmm8, %xmm8
	vaddsd \fo+24(%rsp), %xmm8, %xmm8
	vmovsd %xmm8, O_FO+24(%rsp)
	vsubsd \uo+32(%rsp), %xmm6, %xmm8
	vmulsd %xmm15, %xmm8, %xmm8
	vaddsd \fo+32(%rsp), %xmm8, %xmm8
	vmovsd %xmm8, O_FO+32(%rsp)
.endm

.macro COPYF src
	.irp k,0,8,16,24,32
	mov \src+\k(%rsp), %rax
	mov %rax, O_FO+\k(%rsp)
	.endr
.endm

.macro CHK off
	vmovsd \off(%rsp), %xmm0
	vcmpltsd %xmm0, %xmm1, %xmm2
	vcmpltsd %xmm3, %xmm0, %xmm4
	vandpd %xmm2, %xmm4, %xmm4
	vmovmskpd %xmm4, %eax
	test $1, %eax
	jnz .Lzero
.endm

ni_faceflux:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $FRAME, %rsp
	vmovsd %xmm0, O_TINY(%rsp)
	vmovsd %xmm1, O_SMALLD(%rsp)
	vmovsd %xmm2, O_SMALLP(%rsp)
	vmovsd %xmm3, O_CV(%rsp)
	mov %rdi, %rbx
	lea 168(%rsi), %rbp
	xor %r12d, %r12d
	mov %rdx, %r13
	mov %r8, %r14
	mov %rcx, %r15

.Lloop:
	lea -56(%rbp), %rdi
	lea O_VL(%rsp), %rdx
	xor %r8d, %r8d
	call .Lrecon
	mov %rbp, %rdi
	lea O_VR(%rsp), %rdx
	mov $1, %r8d
	call .Lrecon

	vmovsd O_SMALLD(%rsp), %xmm0
	vmovsd O_SMALLP(%rsp), %xmm1
	.irp o,O_VL,O_VR
	vmovsd \o+0(%rsp), %xmm2
	vmaxsd %xmm2, %xmm0, %xmm2
	vmovsd %xmm2, \o+0(%rsp)
	vmovsd \o+32(%rsp), %xmm2
	vmaxsd %xmm2, %xmm1, %xmm2
	vmovsd %xmm2, \o+32(%rsp)
	.endr

	xor %r9d, %r9d
	test %r15, %r15
	jz 1f
	mov (%r13), %rax
	or 8(%r13), %rax
	jz 1f
	mov $1, %r9d
1:
	vxorpd %xmm1, %xmm1, %xmm1
	vmovsd O_TINY(%rsp), %xmm3
	CHK O_VL+0
	CHK O_VL+32
	CHK O_VR+0
	CHK O_VR+32

	SIDE O_VL, O_FL, O_UL
	SIDE O_VR, O_FR, O_UR

	vmovsd O_VL+40(%rsp), %xmm0
	vmulsd O_VL+32(%rsp), %xmm0, %xmm0
	vdivsd O_VL+0(%rsp), %xmm0, %xmm0
	vsqrtsd %xmm0, %xmm0, %xmm0
	vmovsd O_VR+40(%rsp), %xmm1
	vmulsd O_VR+32(%rsp), %xmm1, %xmm1
	vdivsd O_VR+0(%rsp), %xmm1, %xmm1
	vsqrtsd %xmm1, %xmm1, %xmm1
	vmovsd O_VL+8(%rsp), %xmm2
	vmovsd O_VR+8(%rsp), %xmm3
	vsubsd %xmm0, %xmm2, %xmm4
	vsubsd %xmm1, %xmm3, %xmm5
	vminsd %xmm5, %xmm4, %xmm4
	vaddsd %xmm0, %xmm2, %xmm6
	vaddsd %xmm1, %xmm3, %xmm7
	vmaxsd %xmm7, %xmm6, %xmm6

	vxorpd %xmm14, %xmm14, %xmm14
	test %r9, %r9
	jnz .Lhyb

	vmovsd O_VL+0(%rsp), %xmm0
	vmovsd O_VL+8(%rsp), %xmm1
	vmovsd O_VR+0(%rsp), %xmm2
	vmovsd O_VR+8(%rsp), %xmm3
	vsubsd %xmm3, %xmm6, %xmm7
	vsubsd %xmm1, %xmm4, %xmm8
	vmulsd %xmm7, %xmm2, %xmm9
	vmulsd %xmm8, %xmm0, %xmm10
	vsubsd %xmm10, %xmm9, %xmm11
	vmulsd %xmm3, %xmm9, %xmm12
	vmulsd %xmm1, %xmm10, %xmm13
	vsubsd %xmm13, %xmm12, %xmm12
	vaddsd O_VL+32(%rsp), %xmm12, %xmm12
	vsubsd O_VR+32(%rsp), %xmm12, %xmm12
	vdivsd %xmm11, %xmm12, %xmm12
	vsubsd %xmm1, %xmm12, %xmm13
	vmulsd %xmm10, %xmm13, %xmm13
	vaddsd O_VL+32(%rsp), %xmm13, %xmm13

	vucomisd %xmm14, %xmm4
	jae .Lcopy_FL
	vucomisd %xmm14, %xmm12
	jb .Lright
	vmovapd %xmm4, %xmm15
	STARFLUX O_VL, O_FL, O_UL
	jmp .Ldone
.Lright:
	vucomisd %xmm14, %xmm6
	jb .Lcopy_FR
	vmovapd %xmm6, %xmm15
	STARFLUX O_VR, O_FR, O_UR
	jmp .Ldone

.Lhyb:
	vucomisd %xmm14, %xmm4
	ja .Lcopy_FL
	vucomisd %xmm14, %xmm6
	jb .Lcopy_FR
	vmulsd %xmm4, %xmm6, %xmm13
	vsubsd %xmm4, %xmm6, %xmm12
	.irp k,0,8,16,24,32
	vmovsd O_FL+\k(%rsp), %xmm0
	vmulsd %xmm6, %xmm0, %xmm0
	vmovsd O_FR+\k(%rsp), %xmm1
	vmulsd %xmm4, %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd O_UR+\k(%rsp), %xmm2
	vsubsd O_UL+\k(%rsp), %xmm2, %xmm2
	vmulsd %xmm13, %xmm2, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0
	vdivsd %xmm12, %xmm0, %xmm0
	vmovsd %xmm0, O_FO+\k(%rsp)
	.endr
	jmp .Ldone

.Lcopy_FL:
	COPYF O_FL
	jmp .Ldone
.Lcopy_FR:
	COPYF O_FR
	jmp .Ldone
.Lzero:
	xor %eax, %eax
	.irp k,0,8,16,24,32
	mov %rax, O_FO+\k(%rsp)
	.endr

.Ldone:
	lea -56(%rbp), %rdi
	WCELL %rdi, O_UL
	WCELL %rbp, O_UR
	vmovsd -48(%rbp), %xmm0
	vsubsd 8(%rbp), %xmm0, %xmm0
	vxorpd %xmm14, %xmm14, %xmm14
	vmaxsd %xmm14, %xmm0, %xmm0
	vmulsd O_CV(%rsp), %xmm0, %xmm0
	.irp k,0,8,16,24,32
	vmovsd O_UL+\k(%rsp), %xmm1
	vsubsd O_UR+\k(%rsp), %xmm1, %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vaddsd O_FO+\k(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, \k(%r14)
	.endr

	add $56, %rbp
	add $8, %r13
	add $40, %r14
	inc %r12
	cmp %rbx, %r12
	jbe .Lloop

	vzeroupper
	add $FRAME, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

/* recon: rdi = cell pointer, rdx = out (7 doubles), r8 = 0 plus / 1 minus */
.Lrecon:
	vmovsd 88(%rdi), %xmm0
	vsubsd -24(%rdi), %xmm0, %xmm0
	vandpd ABSM(%rip), %xmm0, %xmm0
	vmovsd 144(%rdi), %xmm1
	vsubsd -80(%rdi), %xmm1, %xmm1
	vandpd ABSM(%rip), %xmm1, %xmm1
	vmaxsd EPS99(%rip), %xmm1, %xmm1
	vdivsd %xmm1, %xmm0, %xmm1
	vmovsd K085(%rip), %xmm2
	vsubsd %xmm1, %xmm2, %xmm2
	vmovsd K085(%rip), %xmm3
	vsubsd K075(%rip), %xmm3, %xmm3
	vdivsd %xmm3, %xmm2, %xmm2
	vminsd ONE(%rip), %xmm2, %xmm2
	vxorpd %xmm4, %xmm4, %xmm4
	vmaxsd %xmm4, %xmm2, %xmm2
	vmovsd 40(%rdi), %xmm3
	vmulsd 32(%rdi), %xmm3, %xmm3
	vdivsd %xmm3, %xmm0, %xmm0
	vmovsd K075(%rip), %xmm3
	vsubsd %xmm0, %xmm3, %xmm3
	vdivsd K05(%rip), %xmm3, %xmm3
	vminsd ONE(%rip), %xmm3, %xmm3
	vmaxsd %xmm2, %xmm3, %xmm3
	vmovsd 64(%rdi), %xmm4
	vmovsd 8(%rdi), %xmm5
	vucomisd %xmm5, %xmm4
	jb 3f
	vmovsd ONE(%rip), %xmm3
3:
	vmovapd %xmm3, %xmm15
	vmovsd ONE(%rip), %xmm14
	vsubsd %xmm15, %xmm14, %xmm14
	xor %esi, %esi
1:
	mov $56, %r9d
	call .Lweno
	vmulsd %xmm15, %xmm0, %xmm13
	vmovsd (%rdi,%rsi), %xmm1
	vmulsd %xmm14, %xmm1, %xmm2
	vaddsd %xmm2, %xmm13, %xmm13
	mov $-56, %r9
	call .Lweno
	vmulsd %xmm15, %xmm0, %xmm0
	vmovsd (%rdi,%rsi), %xmm1
	vmulsd %xmm14, %xmm1, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0
	vsubsd %xmm1, %xmm13, %xmm2
	vsubsd %xmm0, %xmm1, %xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vxorpd %xmm4, %xmm4, %xmm4
	vcmplesd %xmm4, %xmm2, %xmm5
	test %r8, %r8
	jz 2f
	vmovapd %xmm0, %xmm13
2:
	vblendvpd %xmm5, %xmm1, %xmm13, %xmm13
	vmovsd %xmm13, (%rdx,%rsi)
	add $8, %rsi
	cmp $56, %rsi
	jne 1b
	ret

/* weno: rdi cell, rsi byte offset of variable, r9 stride; result xmm0 */
.Lweno:
	lea (%rdi,%r9), %rax
	lea (%rax,%r9), %r10
	mov %rdi, %r11
	sub %r9, %r11
	mov %r11, %rcx
	sub %r9, %rcx
	vmovsd (%rcx,%rsi), %xmm0
	vmovsd (%r11,%rsi), %xmm1
	vmovsd (%rdi,%rsi), %xmm2
	vmovsd (%rax,%rsi), %xmm3
	vmovsd (%r10,%rsi), %xmm4
	vmulsd K13(%rip), %xmm0, %xmm5
	vmulsd K76(%rip), %xmm1, %xmm11
	vsubsd %xmm11, %xmm5, %xmm5
	vmulsd K116(%rip), %xmm2, %xmm11
	vaddsd %xmm11, %xmm5, %xmm5
	vmulsd K56(%rip), %xmm2, %xmm6
	vmulsd K16(%rip), %xmm1, %xmm11
	vsubsd %xmm11, %xmm6, %xmm6
	vmulsd K13(%rip), %xmm3, %xmm11
	vaddsd %xmm11, %xmm6, %xmm6
	vmulsd K13(%rip), %xmm2, %xmm7
	vmulsd K56(%rip), %xmm3, %xmm11
	vaddsd %xmm11, %xmm7, %xmm7
	vmulsd K16(%rip), %xmm4, %xmm11
	vsubsd %xmm11, %xmm7, %xmm7
	/* beta1 */
	vaddsd %xmm1, %xmm1, %xmm11
	vsubsd %xmm11, %xmm0, %xmm12
	vaddsd %xmm2, %xmm12, %xmm12
	vmulsd %xmm12, %xmm12, %xmm12
	vmulsd K1312(%rip), %xmm12, %xmm8
	vaddsd %xmm11, %xmm11, %xmm11
	vsubsd %xmm11, %xmm0, %xmm11
	vmulsd K3(%rip), %xmm2, %xmm12
	vaddsd %xmm12, %xmm11, %xmm11
	vmulsd %xmm11, %xmm11, %xmm11
	vmulsd QUARTER(%rip), %xmm11, %xmm11
	vaddsd %xmm11, %xmm8, %xmm8
	/* beta2 */
	vaddsd %xmm2, %xmm2, %xmm11
	vsubsd %xmm11, %xmm1, %xmm12
	vaddsd %xmm3, %xmm12, %xmm12
	vmulsd %xmm12, %xmm12, %xmm12
	vmulsd K1312(%rip), %xmm12, %xmm9
	vsubsd %xmm3, %xmm1, %xmm12
	vmulsd %xmm12, %xmm12, %xmm12
	vmulsd QUARTER(%rip), %xmm12, %xmm12
	vaddsd %xmm12, %xmm9, %xmm9
	/* beta3 */
	vaddsd %xmm3, %xmm3, %xmm11
	vsubsd %xmm11, %xmm2, %xmm12
	vaddsd %xmm4, %xmm12, %xmm12
	vmulsd %xmm12, %xmm12, %xmm12
	vmulsd K1312(%rip), %xmm12, %xmm10
	vaddsd %xmm11, %xmm11, %xmm11
	vmulsd K3(%rip), %xmm2, %xmm12
	vsubsd %xmm11, %xmm12, %xmm11
	vaddsd %xmm4, %xmm11, %xmm11
	vmulsd %xmm11, %xmm11, %xmm11
	vmulsd QUARTER(%rip), %xmm11, %xmm11
	vaddsd %xmm11, %xmm10, %xmm10
	/* tau */
	vsubsd %xmm10, %xmm8, %xmm11
	vandpd ABSM(%rip), %xmm11, %xmm11
	vaddsd EPS36(%rip), %xmm8, %xmm8
	vdivsd %xmm8, %xmm11, %xmm8
	vaddsd ONE(%rip), %xmm8, %xmm8
	vmulsd G1(%rip), %xmm8, %xmm8
	vaddsd EPS36(%rip), %xmm9, %xmm9
	vdivsd %xmm9, %xmm11, %xmm9
	vaddsd ONE(%rip), %xmm9, %xmm9
	vmulsd G2(%rip), %xmm9, %xmm9
	vaddsd EPS36(%rip), %xmm10, %xmm10
	vdivsd %xmm10, %xmm11, %xmm10
	vaddsd ONE(%rip), %xmm10, %xmm10
	vmulsd G3(%rip), %xmm10, %xmm10
	vmulsd %xmm5, %xmm8, %xmm5
	vmulsd %xmm6, %xmm9, %xmm6
	vmulsd %xmm7, %xmm10, %xmm7
	vaddsd %xmm6, %xmm5, %xmm5
	vaddsd %xmm7, %xmm5, %xmm5
	vaddsd %xmm9, %xmm8, %xmm8
	vaddsd %xmm10, %xmm8, %xmm8
	vdivsd %xmm8, %xmm5, %xmm0
	ret

	.size ni_faceflux, .-ni_faceflux

	.section .rodata
	.balign 16
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
K13:	.double 0.33333333333333331
K76:	.double 1.1666666666666667
K116:	.double 1.8333333333333333
K16:	.double 0.16666666666666666
K56:	.double 0.83333333333333337
K1312:	.double 1.0833333333333333
K3:	.double 3.0
QUARTER:	.double 0.25
EPS36:	.double 1e-36
EPS99:	.double 1e-99
ONE:	.double 1.0
G1:	.double 0.1
G2:	.double 0.6
G3:	.double 0.3
K085:	.double 0.85
K075:	.double 0.75
K05:	.double 0.5
HALF:	.double 0.5

	.section .note.GNU-stack,"",@progbits
