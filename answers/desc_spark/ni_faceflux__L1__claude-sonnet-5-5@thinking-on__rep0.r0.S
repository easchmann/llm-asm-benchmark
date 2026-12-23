	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

# Stack frame (rbp-relative):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#   32 Rprev[7], 88 Lc[7], 144 Rc[7], 200 hybrid, 208 flat, 216 1-flat
#   224 UL, 264 UR, 304 FL, 344 FR (5 each)
#   440 CA, 480 CB, 520 SL, 528 SR

.macro UF b, uo, fo
	movsd \b(%rbp), %xmm0
	movsd %xmm0, \uo(%rbp)
	movsd \b+8(%rbp), %xmm1
	movsd \b+16(%rbp), %xmm2
	movsd \b+24(%rbp), %xmm3
	movsd \b+32(%rbp), %xmm4
	movsd \b+48(%rbp), %xmm5
	movapd %xmm0, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \uo+8(%rbp)
	movapd %xmm0, %xmm7
	mulsd %xmm2, %xmm7
	movsd %xmm7, \uo+16(%rbp)
	movapd %xmm0, %xmm8
	mulsd %xmm3, %xmm8
	movsd %xmm8, \uo+24(%rbp)
	movapd %xmm1, %xmm9
	mulsd %xmm1, %xmm9
	movapd %xmm2, %xmm10
	mulsd %xmm2, %xmm10
	addsd %xmm10, %xmm9
	movapd %xmm3, %xmm10
	mulsd %xmm3, %xmm10
	addsd %xmm10, %xmm9
	movsd k_half(%rip), %xmm10
	mulsd %xmm0, %xmm10
	mulsd %xmm9, %xmm10
	addsd %xmm5, %xmm10
	movsd %xmm10, \uo+32(%rbp)
	# fluxes
	mulsd %xmm1, %xmm0
	movsd %xmm0, \fo(%rbp)
	mulsd %xmm1, %xmm6
	addsd %xmm4, %xmm6
	movsd %xmm6, \fo+8(%rbp)
	mulsd %xmm1, %xmm7
	movsd %xmm7, \fo+16(%rbp)
	mulsd %xmm1, %xmm8
	movsd %xmm8, \fo+24(%rbp)
	addsd %xmm4, %xmm10
	mulsd %xmm1, %xmm10
	movsd %xmm10, \fo+32(%rbp)
.endm

.macro CVEC off, dst
	movsd \off(%rsi), %xmm2
	movsd %xmm2, \dst(%rbp)
	movsd \off+8(%rsi), %xmm3
	movsd \off+16(%rsi), %xmm4
	movsd \off+24(%rsi), %xmm5
	movsd \off+48(%rsi), %xmm6
	movapd %xmm2, %xmm7
	mulsd %xmm3, %xmm7
	movsd %xmm7, \dst+8(%rbp)
	movapd %xmm2, %xmm8
	mulsd %xmm4, %xmm8
	movsd %xmm8, \dst+16(%rbp)
	movapd %xmm2, %xmm9
	mulsd %xmm5, %xmm9
	movsd %xmm9, \dst+24(%rbp)
	movapd %xmm3, %xmm10
	mulsd %xmm3, %xmm10
	movapd %xmm4, %xmm11
	mulsd %xmm4, %xmm11
	addsd %xmm11, %xmm10
	movapd %xmm5, %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm10
	movsd k_half(%rip), %xmm11
	mulsd %xmm2, %xmm11
	mulsd %xmm10, %xmm11
	addsd %xmm6, %xmm11
	movsd %xmm11, \dst+32(%rbp)
.endm

.macro CK reg
	addsd k_eps(%rip), \reg
	movapd %xmm14, %xmm15
	divsd \reg, %xmm15
	addsd k_one(%rip), %xmm15
	movapd %xmm15, \reg
.endm

.macro COPYR
	movups 144(%rbp), %xmm0
	movups %xmm0, 32(%rbp)
	movups 160(%rbp), %xmm0
	movups %xmm0, 48(%rbp)
	movups 176(%rbp), %xmm0
	movups %xmm0, 64(%rbp)
	movsd 192(%rbp), %xmm0
	movsd %xmm0, 80(%rbp)
.endm

.macro COPY5 from
	movups \from(%rbp), %xmm0
	movups %xmm0, (%rbx)
	movups \from+16(%rbp), %xmm0
	movups %xmm0, 16(%rbx)
	movsd \from+32(%rbp), %xmm0
	movsd %xmm0, 32(%rbx)
.endm

.macro OUTF i, reg
	movapd \reg, %xmm8
	subsd \i(%rdx), %xmm8
	mulsd %xmm0, %xmm8
	addsd \i(%rcx), %xmm8
	movsd %xmm8, \i(%rbx)
.endm

ni_faceflux:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $568, %rsp
	movq %rsp, %rbp
	movsd %xmm0, (%rbp)
	movsd %xmm1, 8(%rbp)
	movsd %xmm2, 16(%rbp)
	movsd %xmm3, 24(%rbp)
	movq %rcx, 200(%rbp)
	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %r14
	movq %r8, %rbx
	leaq 112(%r13), %rsi
	call recon
	COPYR
	xorl %r15d, %r15d
.Lloop:
	leaq 3(%r15), %rax
	imulq $56, %rax, %rax
	leaq (%r13,%rax), %rsi
	call recon
	# tiny check
	movsd 32(%rbp), %xmm0
	minsd 88(%rbp), %xmm0
	minsd 64(%rbp), %xmm0
	minsd 120(%rbp), %xmm0
	movsd (%rbp), %xmm1
	ucomisd %xmm0, %xmm1
	ja .Lzero
	movsd 72(%rbp), %xmm2
	mulsd 64(%rbp), %xmm2
	divsd 32(%rbp), %xmm2
	sqrtsd %xmm2, %xmm2
	movsd 128(%rbp), %xmm3
	mulsd 120(%rbp), %xmm3
	divsd 88(%rbp), %xmm3
	sqrtsd %xmm3, %xmm3
	movsd 40(%rbp), %xmm4
	movsd 96(%rbp), %xmm5
	movapd %xmm4, %xmm6
	subsd %xmm2, %xmm6
	movapd %xmm5, %xmm8
	subsd %xmm3, %xmm8
	minsd %xmm8, %xmm6
	movapd %xmm4, %xmm7
	addsd %xmm2, %xmm7
	movapd %xmm5, %xmm9
	addsd %xmm3, %xmm9
	maxsd %xmm9, %xmm7
	movsd %xmm6, 520(%rbp)
	movsd %xmm7, 528(%rbp)
	UF 32, 224, 304
	UF 88, 264, 344
	cmpq $0, 200(%rbp)
	je .Lnormal
	cmpq $0, (%r14,%r15,8)
	jne .Lhll
	cmpq $0, 8(%r14,%r15,8)
	jne .Lhll
.Lnormal:
	movsd 520(%rbp), %xmm6
	movsd 528(%rbp), %xmm7
	xorpd %xmm15, %xmm15
	ucomisd %xmm15, %xmm6
	jae .LcopyFL
	ucomisd %xmm7, %xmm15
	ja .LcopyFR
	# star state
	movsd 40(%rbp), %xmm4
	movsd 96(%rbp), %xmm5
	movapd %xmm6, %xmm8
	subsd %xmm4, %xmm8
	mulsd 32(%rbp), %xmm8
	movapd %xmm7, %xmm9
	subsd %xmm5, %xmm9
	mulsd 88(%rbp), %xmm9
	movapd %xmm9, %xmm10
	mulsd %xmm5, %xmm10
	movapd %xmm8, %xmm11
	mulsd %xmm4, %xmm11
	subsd %xmm11, %xmm10
	addsd 64(%rbp), %xmm10
	subsd 120(%rbp), %xmm10
	movapd %xmm9, %xmm11
	subsd %xmm8, %xmm11
	divsd %xmm11, %xmm10
	movapd %xmm10, %xmm11
	subsd %xmm4, %xmm11
	mulsd %xmm8, %xmm11
	addsd 64(%rbp), %xmm11
	ucomisd %xmm15, %xmm10
	jae .LuseL
	leaq 88(%rbp), %rax
	leaq 264(%rbp), %rdx
	leaq 344(%rbp), %rcx
	movapd %xmm7, %xmm0
	jmp .Lsel
.LuseL:
	leaq 32(%rbp), %rax
	leaq 224(%rbp), %rdx
	leaq 304(%rbp), %rcx
	movapd %xmm6, %xmm0
.Lsel:
	movapd %xmm0, %xmm1
	subsd 8(%rax), %xmm1
	movapd %xmm0, %xmm2
	subsd %xmm10, %xmm2
	movsd (%rax), %xmm3
	mulsd %xmm1, %xmm3
	divsd %xmm2, %xmm3
	movapd %xmm3, %xmm4
	mulsd %xmm10, %xmm4
	movsd 16(%rdx), %xmm5
	mulsd %xmm1, %xmm5
	divsd %xmm2, %xmm5
	movsd 24(%rdx), %xmm6
	mulsd %xmm1, %xmm6
	divsd %xmm2, %xmm6
	movsd 32(%rdx), %xmm7
	mulsd %xmm1, %xmm7
	movapd %xmm11, %xmm8
	mulsd %xmm10, %xmm8
	addsd %xmm8, %xmm7
	movsd 32(%rax), %xmm8
	mulsd 8(%rax), %xmm8
	subsd %xmm8, %xmm7
	divsd %xmm2, %xmm7
	OUTF 0, %xmm3
	OUTF 8, %xmm4
	OUTF 16, %xmm5
	OUTF 24, %xmm6
	OUTF 32, %xmm7
	jmp .Lvisc
.Lhll:
	movsd 520(%rbp), %xmm6
	movsd 528(%rbp), %xmm7
	xorpd %xmm15, %xmm15
	ucomisd %xmm15, %xmm6
	ja .LcopyFL
	ucomisd %xmm7, %xmm15
	ja .LcopyFR
	movapd %xmm7, %xmm4
	mulsd %xmm6, %xmm4
	movapd %xmm7, %xmm5
	subsd %xmm6, %xmm5
	xorl %ecx, %ecx
1:
	movsd 304(%rbp,%rcx), %xmm0
	mulsd %xmm7, %xmm0
	movsd 344(%rbp,%rcx), %xmm1
	mulsd %xmm6, %xmm1
	subsd %xmm1, %xmm0
	movsd 264(%rbp,%rcx), %xmm2
	subsd 224(%rbp,%rcx), %xmm2
	mulsd %xmm4, %xmm2
	addsd %xmm2, %xmm0
	divsd %xmm5, %xmm0
	movsd %xmm0, (%rbx,%rcx)
	addq $8, %rcx
	cmpq $40, %rcx
	jb 1b
	jmp .Lvisc
.LcopyFL:
	COPY5 304
	jmp .Lvisc
.LcopyFR:
	COPY5 344
	jmp .Lvisc
.Lzero:
	xorpd %xmm0, %xmm0
	movups %xmm0, (%rbx)
	movups %xmm0, 16(%rbx)
	movsd %xmm0, 32(%rbx)
.Lvisc:
	movsd 24(%rbp), %xmm0
	xorpd %xmm15, %xmm15
	ucomisd %xmm15, %xmm0
	jne .Ldovisc
	jp .Ldovisc
	jmp .Lnext
.Ldovisc:
	CVEC -56, 440
	CVEC 0, 480
	movsd -48(%rsi), %xmm1
	subsd 8(%rsi), %xmm1
	xorpd %xmm15, %xmm15
	maxsd %xmm15, %xmm1
	mulsd 24(%rbp), %xmm1
	.irp i,0,8,16,24,32
	movsd 440+\i(%rbp), %xmm2
	subsd 480+\i(%rbp), %xmm2
	mulsd %xmm1, %xmm2
	addsd \i(%rbx), %xmm2
	movsd %xmm2, \i(%rbx)
	.endr
.Lnext:
	COPYR
	addq $40, %rbx
	incq %r15
	cmpq %r12, %r15
	jle .Lloop
	addq $568, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

# rsi = pointer to center cell c. Writes left -> 88(%rbp), right -> 144(%rbp)
recon:
	movsd 88(%rsi), %xmm0
	subsd -24(%rsi), %xmm0
	andpd k_abs(%rip), %xmm0
	movsd 144(%rsi), %xmm1
	subsd -80(%rsi), %xmm1
	andpd k_abs(%rip), %xmm1
	maxsd k_1e99(%rip), %xmm1
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2
	movsd 40(%rsi), %xmm3
	mulsd 32(%rsi), %xmm3
	divsd %xmm3, %xmm0
	movsd k_085(%rip), %xmm4
	subsd %xmm2, %xmm4
	divsd k_010(%rip), %xmm4
	minsd k_one(%rip), %xmm4
	xorpd %xmm5, %xmm5
	maxsd %xmm5, %xmm4
	movsd k_one(%rip), %xmm6
	movsd 8(%rsi), %xmm7
	ucomisd 64(%rsi), %xmm7
	jbe 2f
	movsd k_075(%rip), %xmm8
	subsd %xmm0, %xmm8
	divsd k_050(%rip), %xmm8
	minsd k_one(%rip), %xmm8
	maxsd %xmm4, %xmm8
	movapd %xmm8, %xmm6
2:
	minsd k_one(%rip), %xmm6
	movsd %xmm6, 208(%rbp)
	movsd k_one(%rip), %xmm7
	subsd %xmm6, %xmm7
	movsd %xmm7, 216(%rbp)
	xorl %ecx, %ecx
3:
	movsd -112(%rsi,%rcx), %xmm0
	movsd -56(%rsi,%rcx), %xmm1
	movsd (%rsi,%rcx), %xmm2
	movsd 56(%rsi,%rcx), %xmm3
	movsd 112(%rsi,%rcx), %xmm4
	# b1
	movsd k_2(%rip), %xmm14
	mulsd %xmm1, %xmm14
	movapd %xmm0, %xmm11
	subsd %xmm14, %xmm11
	addsd %xmm2, %xmm11
	mulsd %xmm11, %xmm11
	mulsd k_1312(%rip), %xmm11
	movsd k_4(%rip), %xmm14
	mulsd %xmm1, %xmm14
	movapd %xmm0, %xmm15
	subsd %xmm14, %xmm15
	movsd k_3(%rip), %xmm14
	mulsd %xmm2, %xmm14
	addsd %xmm14, %xmm15
	mulsd %xmm15, %xmm15
	mulsd k_025(%rip), %xmm15
	addsd %xmm15, %xmm11
	# b2
	movsd k_2(%rip), %xmm14
	mulsd %xmm2, %xmm14
	movapd %xmm1, %xmm12
	subsd %xmm14, %xmm12
	addsd %xmm3, %xmm12
	mulsd %xmm12, %xmm12
	mulsd k_1312(%rip), %xmm12
	movapd %xmm1, %xmm15
	subsd %xmm3, %xmm15
	mulsd %xmm15, %xmm15
	mulsd k_025(%rip), %xmm15
	addsd %xmm15, %xmm12
	# b3
	movsd k_2(%rip), %xmm14
	mulsd %xmm3, %xmm14
	movapd %xmm2, %xmm13
	subsd %xmm14, %xmm13
	addsd %xmm4, %xmm13
	mulsd %xmm13, %xmm13
	mulsd k_1312(%rip), %xmm13
	movsd k_3(%rip), %xmm14
	mulsd %xmm2, %xmm14
	movsd k_4(%rip), %xmm15
	mulsd %xmm3, %xmm15
	subsd %xmm15, %xmm14
	addsd %xmm4, %xmm14
	mulsd %xmm14, %xmm14
	mulsd k_025(%rip), %xmm14
	addsd %xmm14, %xmm13
	# R1..R3, L1..L3
	movsd k_2(%rip), %xmm5
	mulsd %xmm0, %xmm5
	movsd k_7(%rip), %xmm14
	mulsd %xmm1, %xmm14
	subsd %xmm14, %xmm5
	movsd k_11(%rip), %xmm14
	mulsd %xmm2, %xmm14
	addsd %xmm14, %xmm5
	divsd k_6(%rip), %xmm5
	movsd k_5(%rip), %xmm6
	mulsd %xmm2, %xmm6
	subsd %xmm1, %xmm6
	movsd k_2(%rip), %xmm14
	mulsd %xmm3, %xmm14
	addsd %xmm14, %xmm6
	divsd k_6(%rip), %xmm6
	movsd k_2(%rip), %xmm7
	mulsd %xmm2, %xmm7
	movsd k_5(%rip), %xmm14
	mulsd %xmm3, %xmm14
	addsd %xmm14, %xmm7
	subsd %xmm4, %xmm7
	divsd k_6(%rip), %xmm7
	movsd k_5(%rip), %xmm8
	mulsd %xmm1, %xmm8
	subsd %xmm0, %xmm8
	movsd k_2(%rip), %xmm14
	mulsd %xmm2, %xmm14
	addsd %xmm14, %xmm8
	divsd k_6(%rip), %xmm8
	movsd k_2(%rip), %xmm9
	mulsd %xmm1, %xmm9
	movsd k_5(%rip), %xmm14
	mulsd %xmm2, %xmm14
	addsd %xmm14, %xmm9
	subsd %xmm3, %xmm9
	divsd k_6(%rip), %xmm9
	movsd k_11(%rip), %xmm10
	mulsd %xmm2, %xmm10
	movsd k_7(%rip), %xmm14
	mulsd %xmm3, %xmm14
	subsd %xmm14, %xmm10
	movsd k_2(%rip), %xmm14
	mulsd %xmm4, %xmm14
	addsd %xmm14, %xmm10
	divsd k_6(%rip), %xmm10
	# tau and ck
	movapd %xmm11, %xmm14
	subsd %xmm13, %xmm14
	andpd k_abs(%rip), %xmm14
	CK %xmm11
	CK %xmm12
	CK %xmm13
	# right weights
	movsd k_w01(%rip), %xmm0
	mulsd %xmm11, %xmm0
	movsd k_w06(%rip), %xmm1
	mulsd %xmm12, %xmm1
	movsd k_w03(%rip), %xmm3
	mulsd %xmm13, %xmm3
	movapd %xmm0, %xmm4
	addsd %xmm1, %xmm4
	addsd %xmm3, %xmm4
	divsd %xmm4, %xmm0
	divsd %xmm4, %xmm1
	divsd %xmm4, %xmm3
	mulsd %xmm5, %xmm0
	mulsd %xmm6, %xmm1
	mulsd %xmm7, %xmm3
	addsd %xmm1, %xmm0
	addsd %xmm3, %xmm0
	# left weights
	movsd k_w03(%rip), %xmm1
	mulsd %xmm11, %xmm1
	movsd k_w06(%rip), %xmm3
	mulsd %xmm12, %xmm3
	movsd k_w01(%rip), %xmm4
	mulsd %xmm13, %xmm4
	movapd %xmm1, %xmm14
	addsd %xmm3, %xmm14
	addsd %xmm4, %xmm14
	divsd %xmm14, %xmm1
	divsd %xmm14, %xmm3
	divsd %xmm14, %xmm4
	mulsd %xmm8, %xmm1
	mulsd %xmm9, %xmm3
	mulsd %xmm10, %xmm4
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	# flattening blend
	mulsd 208(%rbp), %xmm1
	movsd 216(%rbp), %xmm15
	mulsd %xmm2, %xmm15
	addsd %xmm15, %xmm1
	mulsd 208(%rbp), %xmm0
	movsd 216(%rbp), %xmm15
	mulsd %xmm2, %xmm15
	addsd %xmm15, %xmm0
	# monotonicity
	movapd %xmm0, %xmm14
	subsd %xmm2, %xmm14
	movapd %xmm2, %xmm15
	subsd %xmm1, %xmm15
	mulsd %xmm15, %xmm14
	xorpd %xmm13, %xmm13
	cmplesd %xmm13, %xmm14
	movapd %xmm14, %xmm15
	andpd %xmm2, %xmm15
	movapd %xmm14, %xmm13
	andnpd %xmm1, %xmm13
	orpd %xmm15, %xmm13
	andnpd %xmm0, %xmm14
	orpd %xmm15, %xmm14
	movsd %xmm13, 88(%rbp,%rcx)
	movsd %xmm14, 144(%rbp,%rcx)
	addq $8, %rcx
	cmpq $56, %rcx
	jne 3b
	# floors
	movsd 88(%rbp), %xmm0
	maxsd 8(%rbp), %xmm0
	movsd %xmm0, 88(%rbp)
	movsd 120(%rbp), %xmm0
	maxsd 16(%rbp), %xmm0
	movsd %xmm0, 120(%rbp)
	movsd 144(%rbp), %xmm0
	maxsd 8(%rbp), %xmm0
	movsd %xmm0, 144(%rbp)
	movsd 176(%rbp), %xmm0
	maxsd 16(%rbp), %xmm0
	movsd %xmm0, 176(%rbp)
	ret

	.size ni_faceflux, .-ni_faceflux

	.section .rodata
	.balign 16
k_abs:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
k_one:	.double 1.0
k_half:	.double 0.5
k_2:	.double 2.0
k_3:	.double 3.0
k_4:	.double 4.0
k_5:	.double 5.0
k_6:	.double 6.0
k_7:	.double 7.0
k_11:	.double 11.0
k_1312:	.double 1.0833333333333333
k_025:	.double 0.25
k_eps:	.double 1e-36
k_w01:	.double 0.1
k_w06:	.double 0.6
k_w03:	.double 0.3
k_085:	.double 0.85
k_010:	.double 0.10
k_075:	.double 0.75
k_050:	.double 0.50
k_1e99:	.double 1e-99
	.section .note.GNU-stack,"",@progbits
