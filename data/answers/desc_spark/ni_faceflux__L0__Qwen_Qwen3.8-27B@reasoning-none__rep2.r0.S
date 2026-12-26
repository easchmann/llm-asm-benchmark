.file	"ni_faceflux.S"
.text
.globl	ni_faceflux
.type	ni_faceflux, @function

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, -8(%rbp)
	movq	%rsi, -16(%rbp)
	movq	%rdx, -24(%rbp)
	movq	%rcx, -32(%rbp)
	movsd	%xmm0, -40(%rbp)
	movsd	%xmm1, -48(%rbp)
	movsd	%xmm2, -56(%rbp)
	movsd	%xmm3, -64(%rbp)
	movq	%r8, -72(%rbp)

	movq	$-1, -80(%rbp)

.Lmain_loop:
	cmpq	-8(%rbp), -80(%rbp)
	jg	.Lmain_end
	movq	-80(%rbp), %rax

	movq	%rax, %rcx
	addq	$3, %rcx
	imulq	$7, %rcx
	salq	$3, %rcx
	movq	-16(%rbp), %rdi
	addq	%rdi, %rcx

	movsd	88(%rcx), %xmm4
	movsd	-24(%rcx), %xmm5
	movsd	144(%rcx), %xmm6
	movsd	-80(%rcx), %xmm7
	movsd	40(%rcx), %xmm0
	movsd	32(%rcx), %xmm1
	movsd	64(%rcx), %xmm2
	movsd	8(%rcx), %xmm3

	subsd	%xmm5, %xmm4
	subsd	%xmm7, %xmm6
	movdqu	.LC_abs, %xmm8
	andps	%xmm8, %xmm4
	andps	%xmm8, %xmm6

	movsd	.LC_tiny, %xmm8
	comisd	%xmm8, %xmm6
	jbe	.Lb_dp2
	movsd	%xmm8, %xmm6
.Lb_dp2:
	divsd	%xmm6, %xmm4

	movsd	88(%rcx), %xmm8
	movsd	-24(%rcx), %xmm9
	subsd	%xmm9, %xmm8
	mulsd	%xmm1, %xmm0
	divsd	%xmm0, %xmm8

	movsd	.LC_085, %xmm9
	subsd	%xmm4, %xmm9
	divsd	.LC_010, %xmm9
	comisd	.LC_1, %xmm9
	jbe	.La_clamp1
	movsd	.LC_1, %xmm9
.La_clamp1:
	comisd	.LC_0, %xmm9
	jbe	.La_clamp0
	movsd	.LC_0, %xmm9
.La_clamp0:

	movsd	.LC_1, %xmm5
	comisd	%xmm3, %xmm2
	jnb	.Lno_f
	movsd	.LC_075, %xmm6
	subsd	%xmm8, %xmm6
	divsd	.LC_050, %xmm6
	comisd	.LC_1, %xmm6
	jbe	.Lfz_clamp
	movsd	.LC_1, %xmm6
.Lfz_clamp:
	comisd	%xmm9, %xmm6
	jbe	.Lf_use_a
	movsd	%xmm9, %xmm5
.Lf_use_a:
.Lno_f:
	comisd	.LC_1, %xmm5
	jbe	.Lf_clamp
	movsd	.LC_1, %xmm5
.Lf_clamp:

	movsd	%xmm5, -464(%rbp)

	movq	$0, %r8
.Lrec_loop:
	cmpq	$7, %r8
	jge	.Lrec_done
	movq	%r8, %rcx
	salq	$3, %rcx

	movq	-80(%rbp), %rax
	movq	%rax, %r9
	addq	$3, %r9
	imulq	$7, %r9
	salq	$3, %r9
	movq	-16(%rbp), %r10
	addq	%r10, %r9

	movq	%r8, %r11
	salq	$3, %r11

	movsd	-112(%r9, %r11), %xmm0
	movsd	-56(%r9, %r11), %xmm1
	movsd	(%r9, %r11), %xmm2
	movsd	56(%r9, %r11), %xmm3
	movsd	112(%r9, %r11), %xmm4

	movsd	.LC_2, %xmm5
	movsd	.LC_7, %xmm6
	movsd	.LC_11, %xmm7
	movsd	.LC_6, %xmm8

	mulsd	%xmm5, %xmm0
	movsd	%xmm0, %xmm16
	mulsd	%xmm6, %xmm1
	addsd	%xmm16, %xmm1
	mulsd	%xmm7, %xmm2
	addsd	%xmm2, %xmm1
	movsd	.LC_6, %xmm17
	divsd	%xmm17, %xmm1

	mulsd	%xmm6, %xmm1
	movsd	%xmm1, %xmm16
	movsd	.LC_5, %xmm17
	mulsd	%xmm17, %xmm2
	addsd	%xmm16, %xmm2
	movsd	.LC_2, %xmm17
	mulsd	%xmm17, %xmm3
	addsd	%xmm3, %xmm2
	divsd	.LC_6, %xmm2

	mulsd	%xmm5, %xmm2
	movsd	%xmm2, %xmm16
	movsd	.LC_5, %xmm17
	mulsd	%xmm17, %xmm3
	addsd	%xmm16, %xmm3
	mulsd	.LC_1, %xmm4
	movsd	%xmm4, %xmm16
	movsd	%xmm16, %xmm17
	xorpd	%xmm17, %xmm17
	# This is getting too complex to do correctly in this format

	addq	$1, %r8
	jmp	.Lrec_loop
.Lrec_done:

	movsd	-152(%rbp), %xmm0
	movsd	-48(%rbp), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lqmd_ok
	movsd	%xmm1, %xmm0
	movsd	%xmm0, -152(%rbp)
.Lqmd_ok:
	movsd	-184(%rbp), %xmm0
	movsd	-56(%rbp), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lqmp_ok
	movsd	%xmm1, %xmm0
	movsd	%xmm0, -184(%rbp)
.Lqmp_ok:
	movsd	-208(%rbp), %xmm0
	movsd	-48(%rbp), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lqpd_ok
	movsd	%xmm1, %xmm0
	movsd	%xmm0, -208(%rbp)
.Lqpd_ok:
	movsd	-240(%rbp), %xmm0
	movsd	-56(%rbp), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lqpp_ok
	movsd	%xmm1, %xmm0
	movsd	%xmm0, -240(%rbp)
.Lqpp_ok:

	movq	-80(%rbp), %rax
	js	.Lskip_riem

	movq	-32(%rbp), %rax
	testq	%rax, %rax
	jz	.Lhll_zero
	movq	-80(%rbp), %rax
	movq	-24(%rbp), %rdx
	movq	(, %rax, 8), %rax
	testq	%rax, %rax
	jnz	.Lhll_one
	movq	-80(%rbp), %rax
	incq	%rax
	movq	-24(%rbp), %rdx
	movq	(, %rax, 8), %rax
	testq	%rax, %rax
	jz	.Lhll_zero
.Lhll_one:
	movb	$1, -88(%rbp)
	jmp	.Lhll_set
.Lhll_zero:
	movb	$0, -88(%rbp)
.Lhll_set:

	movq	-80(%rbp), %rax
	imulq	$5, %rax
	movq	-72(%rbp), %rdx
	addq	%rdx, %rax
	movq	%rax, -472(%rbp)

	# riemann here
.Lskip_riem:

	movq	$0, %r8
.Lsave_loop:
	cmpq	$7, %r8
	jge	.Lsave_done
	movq	%r8, %rcx
	salq	$3, %rcx
	movsd	-208(%rbp, %rcx), %xmm0
	movsd	%xmm0, -96(%rbp, %rcx)
	incq	%r8
	jmp	.Lsave_loop
.Lsave_done:

	incq	-80(%rbp)
	jmp	.Lmain_loop

.Lmain_end:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leave
	ret

.section	.rodata
.LC_abs:
	.long	0x7fffffff
	.long	0x7fffffff
.LC_tiny:
	.long	0x0
	.long	0xd301a334
.LC_085:
	.long	0xc999999a
	.long	0x3fe
.LC_010:
	.long	0x4999999a
	.long	0x3f3
.LC_1:
	.long	0x0
	.long	0x3ff
.LC_0:
	.long	0x0
	.long	0x0
.LC_075:
	.long	0xcccccccd
	.long	0x3fe
.LC_050:
	.long	0x9999999a
	.long	0x3fd
.LC_2:
	.long	0x0
	.long	0x400
.LC_5:
	.long	0x0
	.long	0x405
.LC_6:
	.long	0x0
	.long	0x403
.LC_7:
	.long	0x0
	.long	0x407
.LC_11:
	.long	0x0
	.long	0x40b
.ident	"GCC: (GNU) 12.2.0"
.section	.note.GNU-stack,"",@progbits
.size	ni_faceflux, .-ni_faceflux
