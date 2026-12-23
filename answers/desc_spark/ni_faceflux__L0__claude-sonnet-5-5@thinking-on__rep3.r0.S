	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

	.equ O_PREV, 0
	.equ O_QM,   56
	.equ O_QP,   112
	.equ O_UL,   168
	.equ O_UR,   208
	.equ O_FL,   248
	.equ O_FR,   288
	.equ O_US,   328
	.equ O_TINY, 368
	.equ O_SD,   376
	.equ O_SP,   384
	.equ O_CV,   392
	.equ O_HYB,  400
	.equ O_SL,   408
	.equ O_SR,   416
	.equ O_UA,   440
	.equ O_UB,   480
	.equ O_NU,   520
	.equ FRAME,  544

ni_faceflux:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $FRAME, %rsp
	movq %rsp, %rbp
	movq %rsi, %rbx
	movq %rdx, %r12
	movq %r8, %r13
	movq %rdi, %r15
	movq %rcx, O_HYB(%rbp)
	movsd %xmm0, O_TINY(%rbp)
	movsd %xmm1, O_SD(%rbp)
	movsd %xmm2, O_SP(%rbp)
	movsd %xmm3, O_CV(%rbp)
	movq $-1, %r14

.Lmain:
	leaq 3(%r14), %rax
	imulq $56, %rax, %rax
	leaq (%rbx,%rax), %rdi
	call .Lflat
	movapd %xmm0, %xmm15
	leaq O_QM(%rbp), %rsi
	leaq O_QP(%rbp), %rdx
	call .Lrecon

	testq %r14, %r14
	js .Lnoflux

	# hll flag
	xorl %r11d, %r11d
	cmpq $0, O_HYB(%rbp)
	je .Lhdone
	cmpq $0, (%r12,%r14,8)
	jne .Lhyes
	cmpq $0, 8(%r12,%r14,8)
	je .Lhdone
.Lhyes:
	movl $1, %r11d
.Lhdone:
	leaq (%r14,%r14,4), %rax
	leaq (%r13,%rax,8), %r10
	leaq O_PREV(%rbp), %r8
	leaq O_QM(%rbp), %r9
	call .Lriemann

	movsd O_CV(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jne .Lvis
	jnp .Lnoflux
.Lvis:
	leaq 2(%r14), %rax
	imulq $56, %rax, %rax
	leaq (%rbx,%rax), %rdi
	movsd 8(%rdi), %xmm2
	subsd 64(%rdi), %xmm2
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, O_NU(%rbp)
	leaq O_UA(%rbp), %rsi
	call .Lcons
	addq $56, %rdi
	leaq O_UB(%rbp), %rsi
	call .Lcons
	leaq (%r14,%r14,4), %rax
	leaq (%r13,%rax,8), %r10
	xorl %ecx, %ecx
.Lvloop:
	movsd O_UA(%rbp,%rcx), %xmm0
	subsd O_UB(%rbp,%rcx), %xmm0
	mulsd O_NU(%rbp), %xmm0
	addsd (%r10,%rcx), %xmm0
	movsd %xmm0, (%r10,%rcx)
	addq $8, %rcx
	cmpq $40, %rcx
	jb .Lvloop

.Lnoflux:
	xorl %ecx, %ecx
.Lcp:
	movsd O_QP(%rbp,%rcx), %xmm0
	movsd %xmm0, O_PREV(%rbp,%rcx)
	addq $8, %rcx
	cmpq $56, %rcx
	jb .Lcp
	incq %r14
	cmpq %r15, %r14
	jle .Lmain

	addq $FRAME, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

# ---------------- flattening: rdi = Q(i,0), returns xmm0
.Lflat:
	movsd 88(%rdi), %xmm0
	subsd -24(%rdi), %xmm0
	movsd 144(%rdi), %xmm1
	subsd -80(%rdi), %xmm1
	andpd ABSMASK(%rip), %xmm0
	andpd ABSMASK(%rip), %xmm1
	maxsd K1e99(%rip), %xmm1
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2
	movsd 40(%rdi), %xmm3
	mulsd 32(%rdi), %xmm3
	movapd %xmm0, %xmm4
	divsd %xmm3, %xmm4
	movsd K085(%rip), %xmm5
	subsd %xmm2, %xmm5
	divsd K010(%rip), %xmm5
	minsd K1(%rip), %xmm5
	xorpd %xmm6, %xmm6
	maxsd %xmm6, %xmm5
	movsd K1(%rip), %xmm0
	movsd 64(%rdi), %xmm6
	ucomisd 8(%rdi), %xmm6
	jae .Lflatend
	movsd K075(%rip), %xmm6
	subsd %xmm4, %xmm6
	divsd K05(%rip), %xmm6
	minsd K1(%rip), %xmm6
	movapd %xmm5, %xmm0
	maxsd %xmm6, %xmm0
.Lflatend:
	minsd K1(%rip), %xmm0
	ret

# ---------------- reconstruct: rdi = Q(c,0), xmm15 = f, rsi = qm, rdx = qp
.Lrecon:
	xorl %ecx, %ecx
.Lrv:
	movsd -112(%rdi,%rcx), %xmm0
	movsd -56(%rdi,%rcx), %xmm1
	movsd (%rdi,%rcx), %xmm2
	movsd 56(%rdi,%rcx), %xmm3
	movsd 112(%rdi,%rcx), %xmm4
	# cp1
	movapd %xmm0, %xmm5
	mulsd K2(%rip), %xmm5
	movapd %xmm1, %xmm6
	mulsd K7(%rip), %xmm6
	subsd %xmm6, %xmm5
	movapd %xmm2, %xmm6
	mulsd K11(%rip), %xmm6
	addsd %xmm6, %xmm5
	divsd K6(%rip), %xmm5
	# cp2
	movapd %xmm2, %xmm6
	mulsd K5(%rip), %xmm6
	subsd %xmm1, %xmm6
	movapd %xmm3, %xmm7
	mulsd K2(%rip), %xmm7
	addsd %xmm7, %xmm6
	divsd K6(%rip), %xmm6
	# cp3
	movapd %xmm2, %xmm7
	mulsd K2(%rip), %xmm7
	movapd %xmm3, %xmm8
	mulsd K5(%rip), %xmm8
	addsd %xmm8, %xmm7
	subsd %xmm4, %xmm7
	divsd K6(%rip), %xmm7
	# cm1
	movapd %xmm1, %xmm8
	mulsd K5(%rip), %xmm8
	subsd %xmm0, %xmm8
	movapd %xmm2, %xmm9
	mulsd K2(%rip), %xmm9
	addsd %xmm9, %xmm8
	divsd K6(%rip), %xmm8
	# cm2
	movapd %xmm1, %xmm9
	mulsd K2(%rip), %xmm9
	movapd %xmm2, %xmm10
	mulsd K5(%rip), %xmm10
	addsd %xmm10, %xmm9
	subsd %xmm3, %xmm9
	divsd K6(%rip), %xmm9
	# cm3
	movapd %xmm2, %xmm10
	mulsd K11(%rip), %xmm10
	movapd %xmm3, %xmm11
	mulsd K7(%rip), %xmm11
	subsd %xmm11, %xmm10
	movapd %xmm4, %xmm11
	mulsd K2(%rip), %xmm11
	addsd %xmm11, %xmm10
	divsd K6(%rip), %xmm10
	# b1
	movapd %xmm1, %xmm12
	mulsd K2(%rip), %xmm12
	movapd %xmm0, %xmm11
	subsd %xmm12, %xmm11
	addsd %xmm2, %xmm11
	mulsd %xmm11, %xmm11
	mulsd K1312(%rip), %xmm11
	movapd %xmm1, %xmm12
	mulsd K4(%rip), %xmm12
	movapd %xmm0, %xmm13
	subsd %xmm12, %xmm13
	movapd %xmm2, %xmm12
	mulsd K3(%rip), %xmm12
	addsd %xmm12, %xmm13
	mulsd %xmm13, %xmm13
	mulsd K025(%rip), %xmm13
	addsd %xmm13, %xmm11
	# b2
	movapd %xmm2, %xmm13
	mulsd K2(%rip), %xmm13
	movapd %xmm1, %xmm12
	subsd %xmm13, %xmm12
	addsd %xmm3, %xmm12
	mulsd %xmm12, %xmm12
	mulsd K1312(%rip), %xmm12
	movapd %xmm1, %xmm13
	subsd %xmm3, %xmm13
	mulsd %xmm13, %xmm13
	mulsd K025(%rip), %xmm13
	addsd %xmm13, %xmm12
	# b3
	movapd %xmm3, %xmm14
	mulsd K2(%rip), %xmm14
	movapd %xmm2, %xmm13
	subsd %xmm14, %xmm13
	addsd %xmm4, %xmm13
	mulsd %xmm13, %xmm13
	mulsd K1312(%rip), %xmm13
	movapd %xmm2, %xmm14
	mulsd K3(%rip), %xmm14
	mulsd K4(%rip), %xmm3
	subsd %xmm3, %xmm14
	addsd %xmm4, %xmm14
	mulsd %xmm14, %xmm14
	mulsd K025(%rip), %xmm14
	addsd %xmm14, %xmm13
	# tau
	movapd %xmm11, %xmm0
	subsd %xmm13, %xmm0
	andpd ABSMASK(%rip), %xmm0
	movapd %xmm11, %xmm1
	addsd K1e36(%rip), %xmm1
	movapd %xmm0, %xmm3
	divsd %xmm1, %xmm3
	addsd K1(%rip), %xmm3
	addsd K1e36(%rip), %xmm12
	movapd %xmm0, %xmm4
	divsd %xmm12, %xmm4
	addsd K1(%rip), %xmm4
	addsd K1e36(%rip), %xmm13
	divsd %xmm13, %xmm0
	addsd K1(%rip), %xmm0
	# B1=xmm3 B2=xmm4 B3=xmm0
	# up
	movapd %xmm3, %xmm11
	mulsd K01(%rip), %xmm11
	movapd %xmm4, %xmm12
	mulsd K06(%rip), %xmm12
	movapd %xmm0, %xmm13
	mulsd K03(%rip), %xmm13
	movapd %xmm11, %xmm14
	addsd %xmm12, %xmm14
	addsd %xmm13, %xmm14
	divsd %xmm14, %xmm11
	mulsd %xmm5, %xmm11
	divsd %xmm14, %xmm12
	mulsd %xmm6, %xmm12
	addsd %xmm12, %xmm11
	divsd %xmm14, %xmm13
	mulsd %xmm7, %xmm13
	addsd %xmm13, %xmm11
	# um
	movapd %xmm3, %xmm1
	mulsd K03(%rip), %xmm1
	movapd %xmm4, %xmm12
	mulsd K06(%rip), %xmm12
	mulsd K01(%rip), %xmm0
	movapd %xmm1, %xmm14
	addsd %xmm12, %xmm14
	addsd %xmm0, %xmm14
	divsd %xmm14, %xmm1
	mulsd %xmm8, %xmm1
	divsd %xmm14, %xmm12
	mulsd %xmm9, %xmm12
	addsd %xmm12, %xmm1
	divsd %xmm14, %xmm0
	mulsd %xmm10, %xmm0
	addsd %xmm0, %xmm1
	# blend
	movsd K1(%rip), %xmm13
	subsd %xmm15, %xmm13
	mulsd %xmm2, %xmm13
	mulsd %xmm15, %xmm1
	addsd %xmm13, %xmm1
	mulsd %xmm15, %xmm11
	addsd %xmm13, %xmm11
	movapd %xmm11, %xmm12
	subsd %xmm2, %xmm12
	movapd %xmm2, %xmm14
	subsd %xmm1, %xmm14
	mulsd %xmm14, %xmm12
	xorpd %xmm14, %xmm14
	ucomisd %xmm12, %xmm14
	jb .Lnomono
	movapd %xmm2, %xmm1
	movapd %xmm2, %xmm11
.Lnomono:
	movsd %xmm1, (%rsi,%rcx)
	movsd %xmm11, (%rdx,%rcx)
	addq $8, %rcx
	cmpq $56, %rcx
	jb .Lrv
	movsd (%rsi), %xmm0
	maxsd O_SD(%rbp), %xmm0
	movsd %xmm0, (%rsi)
	movsd 32(%rsi), %xmm0
	maxsd O_SP(%rbp), %xmm0
	movsd %xmm0, 32(%rsi)
	movsd (%rdx), %xmm0
	maxsd O_SD(%rbp), %xmm0
	movsd %xmm0, (%rdx)
	movsd 32(%rdx), %xmm0
	maxsd O_SP(%rbp), %xmm0
	movsd %xmm0, 32(%rdx)
	ret

# ---------------- cons: rdi = prim ptr, rsi = u out
.Lcons:
	movsd (%rdi), %xmm0
	movsd %xmm0, (%rsi)
	movsd 8(%rdi), %xmm1
	movsd 16(%rdi), %xmm2
	movsd 24(%rdi), %xmm3
	movapd %xmm0, %xmm4
	mulsd %xmm1, %xmm4
	movsd %xmm4, 8(%rsi)
	movapd %xmm0, %xmm4
	mulsd %xmm2, %xmm4
	movsd %xmm4, 16(%rsi)
	movapd %xmm0, %xmm4
	mulsd %xmm3, %xmm4
	movsd %xmm4, 24(%rsi)
	mulsd %xmm1, %xmm1
	mulsd %xmm2, %xmm2
	mulsd %xmm3, %xmm3
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	mulsd K05(%rip), %xmm0
	mulsd %xmm1, %xmm0
	addsd 48(%rdi), %xmm0
	movsd %xmm0, 32(%rsi)
	ret

# ---------------- phys: rdi = prim, rsi = u, rdx = f out
.Lphys:
	movsd 8(%rdi), %xmm0
	movsd (%rsi), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, (%rdx)
	movsd 8(%rsi), %xmm1
	mulsd %xmm0, %xmm1
	addsd 32(%rdi), %xmm1
	movsd %xmm1, 8(%rdx)
	movsd 16(%rsi), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, 16(%rdx)
	movsd 24(%rsi), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, 24(%rdx)
	movsd 32(%rsi), %xmm1
	addsd 32(%rdi), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, 32(%rdx)
	ret

# ---------------- riemann: r8 = L, r9 = R, r10 = F, r11 = hll
.Lriemann:
	movsd (%r8), %xmm0
	minsd (%r9), %xmm0
	minsd 32(%r8), %xmm0
	minsd 32(%r9), %xmm0
	ucomisd O_TINY(%rbp), %xmm0
	jb .Lrzero
	movsd 40(%r8), %xmm0
	mulsd 32(%r8), %xmm0
	divsd (%r8), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd 40(%r9), %xmm1
	mulsd 32(%r9), %xmm1
	divsd (%r9), %xmm1
	sqrtsd %xmm1, %xmm1
	movsd 8(%r8), %xmm2
	subsd %xmm0, %xmm2
	movsd 8(%r9), %xmm3
	subsd %xmm1, %xmm3
	minsd %xmm3, %xmm2
	movsd 8(%r8), %xmm4
	addsd %xmm0, %xmm4
	movsd 8(%r9), %xmm5
	addsd %xmm1, %xmm5
	maxsd %xmm5, %xmm4
	movsd %xmm2, O_SL(%rbp)
	movsd %xmm4, O_SR(%rbp)
	movq %r8, %rdi
	leaq O_UL(%rbp), %rsi
	call .Lcons
	movq %r9, %rdi
	leaq O_UR(%rbp), %rsi
	call .Lcons
	movq %r8, %rdi
	leaq O_UL(%rbp), %rsi
	leaq O_FL(%rbp), %rdx
	call .Lphys
	movq %r9, %rdi
	leaq O_UR(%rbp), %rsi
	leaq O_FR(%rbp), %rdx
	call .Lphys
	movsd O_SL(%rbp), %xmm2
	movsd O_SR(%rbp), %xmm4
	xorpd %xmm0, %xmm0
	testq %r11, %r11
	jz .Lhllc
	# HLL
	ucomisd %xmm0, %xmm2
	ja .Lcopyfl
	ucomisd %xmm0, %xmm4
	jb .Lcopyfr
	movapd %xmm4, %xmm6
	mulsd %xmm2, %xmm6
	movapd %xmm4, %xmm7
	subsd %xmm2, %xmm7
	xorl %ecx, %ecx
.Lhll:
	movsd O_FL(%rbp,%rcx), %xmm0
	mulsd %xmm4, %xmm0
	movsd O_FR(%rbp,%rcx), %xmm1
	mulsd %xmm2, %xmm1
	subsd %xmm1, %xmm0
	movsd O_UR(%rbp,%rcx), %xmm1
	subsd O_UL(%rbp,%rcx), %xmm1
	mulsd %xmm6, %xmm1
	addsd %xmm1, %xmm0
	divsd %xmm7, %xmm0
	movsd %xmm0, (%r10,%rcx)
	addq $8, %rcx
	cmpq $40, %rcx
	jb .Lhll
	ret

.Lhllc:
	ucomisd %xmm0, %xmm2
	jae .Lcopyfl
	ucomisd %xmm0, %xmm4
	jb .Lcopyfr
	movapd %xmm2, %xmm0
	subsd 8(%r8), %xmm0
	mulsd (%r8), %xmm0
	movapd %xmm4, %xmm1
	subsd 8(%r9), %xmm1
	mulsd (%r9), %xmm1
	movapd %xmm1, %xmm5
	mulsd 8(%r9), %xmm5
	movapd %xmm0, %xmm6
	mulsd 8(%r8), %xmm6
	subsd %xmm6, %xmm5
	addsd 32(%r8), %xmm5
	subsd 32(%r9), %xmm5
	movapd %xmm1, %xmm6
	subsd %xmm0, %xmm6
	divsd %xmm6, %xmm5
	movapd %xmm5, %xmm6
	subsd 8(%r8), %xmm6
	mulsd %xmm0, %xmm6
	addsd 32(%r8), %xmm6
	xorpd %xmm7, %xmm7
	ucomisd %xmm7, %xmm5
	jb .Lright
	movq %r8, %rdi
	leaq O_UL(%rbp), %rsi
	leaq O_FL(%rbp), %rdx
	jmp .Lstar
.Lright:
	movq %r9, %rdi
	leaq O_UR(%rbp), %rsi
	leaq O_FR(%rbp), %rdx
	movapd %xmm4, %xmm2
.Lstar:
	movapd %xmm2, %xmm0
	subsd 8(%rdi), %xmm0
	movapd %xmm2, %xmm1
	subsd %xmm5, %xmm1
	movsd (%rdi), %xmm3
	mulsd %xmm0, %xmm3
	divsd %xmm1, %xmm3
	movsd %xmm3, O_US(%rbp)
	movsd 16(%rsi), %xmm4
	mulsd %xmm0, %xmm4
	divsd %xmm1, %xmm4
	movsd %xmm4, O_US+16(%rbp)
	movsd 24(%rsi), %xmm4
	mulsd %xmm0, %xmm4
	divsd %xmm1, %xmm4
	movsd %xmm4, O_US+24(%rbp)
	mulsd %xmm5, %xmm3
	movsd %xmm3, O_US+8(%rbp)
	movsd 32(%rsi), %xmm4
	mulsd %xmm0, %xmm4
	movapd %xmm6, %xmm7
	mulsd %xmm5, %xmm7
	addsd %xmm7, %xmm4
	movsd 32(%rdi), %xmm7
	mulsd 8(%rdi), %xmm7
	subsd %xmm7, %xmm4
	divsd %xmm1, %xmm4
	movsd %xmm4, O_US+32(%rbp)
	xorl %ecx, %ecx
.Lsf:
	movsd O_US(%rbp,%rcx), %xmm0
	subsd (%rsi,%rcx), %xmm0
	mulsd %xmm2, %xmm0
	addsd (%rdx,%rcx), %xmm0
	movsd %xmm0, (%r10,%rcx)
	addq $8, %rcx
	cmpq $40, %rcx
	jb .Lsf
	ret

.Lcopyfl:
	leaq O_FL(%rbp), %rsi
	jmp .Lcopy
.Lcopyfr:
	leaq O_FR(%rbp), %rsi
.Lcopy:
	xorl %ecx, %ecx
.Lcl:
	movsd (%rsi,%rcx), %xmm0
	movsd %xmm0, (%r10,%rcx)
	addq $8, %rcx
	cmpq $40, %rcx
	jb .Lcl
	ret

.Lrzero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%r10)
	movsd %xmm0, 8(%r10)
	movsd %xmm0, 16(%r10)
	movsd %xmm0, 24(%r10)
	movsd %xmm0, 32(%r10)
	ret

	.size ni_faceflux, .-ni_faceflux

	.section .rodata
	.align 16
ABSMASK:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
	.align 8
K1:	.double 1.0
K2:	.double 2.0
K3:	.double 3.0
K4:	.double 4.0
K5:	.double 5.0
K6:	.double 6.0
K7:	.double 7.0
K11:	.double 11.0
K05:	.double 0.5
K025:	.double 0.25
K01:	.double 0.1
K03:	.double 0.3
K06:	.double 0.6
K085:	.double 0.85
K010:	.double 0.10
K075:	.double 0.75
K1e99:	.double 1e-99
K1e36:	.double 1e-36
K1312:	.quad 0x3FF1555555555555

	.section .note.GNU-stack,"",@progbits
