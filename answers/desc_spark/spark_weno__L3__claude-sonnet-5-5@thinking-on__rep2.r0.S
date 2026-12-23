	.text
	.globl spark_weno
	.type spark_weno, @function

# per-variable macro: \off = byte offset of variable within the cell (8*v)
.macro WENO off
	vmovsd	\off(%rsi), %xmm4
	vmovsd	\off+56(%rsi), %xmm5
	vmovsd	\off+112(%rsi), %xmm6
	vmovsd	\off+168(%rsi), %xmm7
	vmovsd	\off+224(%rsi), %xmm8

	# b1 -> xmm9
	vaddsd	%xmm6, %xmm4, %xmm14
	vmulsd	k_two(%rip), %xmm5, %xmm15
	vsubsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vmulsd	k_c1312(%rip), %xmm14, %xmm9
	vmulsd	k_four(%rip), %xmm5, %xmm15
	vsubsd	%xmm15, %xmm4, %xmm14
	vmulsd	k_three(%rip), %xmm6, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vmulsd	k_quarter(%rip), %xmm14, %xmm14
	vaddsd	%xmm14, %xmm9, %xmm9

	# b2 -> xmm10
	vaddsd	%xmm7, %xmm5, %xmm14
	vmulsd	k_two(%rip), %xmm6, %xmm15
	vsubsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vmulsd	k_c1312(%rip), %xmm14, %xmm10
	vsubsd	%xmm7, %xmm5, %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vmulsd	k_quarter(%rip), %xmm14, %xmm14
	vaddsd	%xmm14, %xmm10, %xmm10

	# b3 -> xmm11
	vaddsd	%xmm8, %xmm6, %xmm14
	vmulsd	k_two(%rip), %xmm7, %xmm15
	vsubsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vmulsd	k_c1312(%rip), %xmm14, %xmm11
	vmulsd	k_three(%rip), %xmm6, %xmm14
	vmulsd	k_four(%rip), %xmm7, %xmm15
	vsubsd	%xmm15, %xmm14, %xmm14
	vaddsd	%xmm8, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm14, %xmm14
	vmulsd	k_quarter(%rip), %xmm14, %xmm14
	vaddsd	%xmm14, %xmm11, %xmm11

	# tau
	vsubsd	%xmm11, %xmm9, %xmm12
	vandpd	k_abs(%rip), %xmm12, %xmm12

	# c1..c3
	vaddsd	k_eps(%rip), %xmm9, %xmm9
	vdivsd	%xmm9, %xmm12, %xmm15
	vaddsd	k_one(%rip), %xmm15, %xmm9
	vaddsd	k_eps(%rip), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm12, %xmm15
	vaddsd	k_one(%rip), %xmm15, %xmm10
	vaddsd	k_eps(%rip), %xmm11, %xmm11
	vdivsd	%xmm11, %xmm12, %xmm15
	vaddsd	k_one(%rip), %xmm15, %xmm11

	# right face
	vmulsd	k_two(%rip), %xmm4, %xmm13
	vmulsd	k_seven(%rip), %xmm5, %xmm12
	vsubsd	%xmm12, %xmm13, %xmm13
	vmulsd	k_eleven(%rip), %xmm6, %xmm12
	vaddsd	%xmm12, %xmm13, %xmm13
	vmulsd	k_p1(%rip), %xmm9, %xmm14
	vmulsd	%xmm14, %xmm13, %xmm13

	vmulsd	k_five(%rip), %xmm6, %xmm15
	vsubsd	%xmm5, %xmm15, %xmm15
	vmulsd	k_two(%rip), %xmm7, %xmm12
	vaddsd	%xmm12, %xmm15, %xmm15
	vmulsd	k_p6(%rip), %xmm10, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm14
	vmulsd	%xmm12, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm13

	vmulsd	k_two(%rip), %xmm6, %xmm15
	vmulsd	k_five(%rip), %xmm7, %xmm12
	vaddsd	%xmm12, %xmm15, %xmm15
	vsubsd	%xmm8, %xmm15, %xmm15
	vmulsd	k_p3(%rip), %xmm11, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm14
	vmulsd	%xmm12, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm13

	vmulsd	k_six(%rip), %xmm14, %xmm14
	vdivsd	%xmm14, %xmm13, %xmm13
	vmovsd	%xmm13, \off(%r8)

	# left face
	vmulsd	k_five(%rip), %xmm5, %xmm13
	vsubsd	%xmm4, %xmm13, %xmm13
	vmulsd	k_two(%rip), %xmm6, %xmm12
	vaddsd	%xmm12, %xmm13, %xmm13
	vmulsd	k_p3(%rip), %xmm9, %xmm14
	vmulsd	%xmm14, %xmm13, %xmm13

	vmulsd	k_two(%rip), %xmm5, %xmm15
	vmulsd	k_five(%rip), %xmm6, %xmm12
	vaddsd	%xmm12, %xmm15, %xmm15
	vsubsd	%xmm7, %xmm15, %xmm15
	vmulsd	k_p6(%rip), %xmm10, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm14
	vmulsd	%xmm12, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm13

	vmulsd	k_eleven(%rip), %xmm6, %xmm15
	vmulsd	k_seven(%rip), %xmm7, %xmm12
	vsubsd	%xmm12, %xmm15, %xmm15
	vmulsd	k_two(%rip), %xmm8, %xmm12
	vaddsd	%xmm12, %xmm15, %xmm15
	vmulsd	k_p1(%rip), %xmm11, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm14
	vmulsd	%xmm12, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm13

	vmulsd	k_six(%rip), %xmm14, %xmm14
	vdivsd	%xmm14, %xmm13, %xmm13      # left in xmm13

	vmovsd	\off(%r8), %xmm9            # right in xmm9

	# flatten mix
	vmulsd	%xmm2, %xmm9, %xmm9
	vmulsd	%xmm3, %xmm6, %xmm12
	vaddsd	%xmm12, %xmm9, %xmm9
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	%xmm12, %xmm13, %xmm13

	# monotonicity check
	vsubsd	%xmm6, %xmm9, %xmm14
	vsubsd	%xmm13, %xmm6, %xmm15
	vmulsd	%xmm15, %xmm14, %xmm14
	vxorpd	%xmm15, %xmm15, %xmm15
	vcmplesd %xmm15, %xmm14, %xmm14
	vblendvpd %xmm14, %xmm6, %xmm9, %xmm9
	vblendvpd %xmm14, %xmm6, %xmm13, %xmm13

	vmovsd	%xmm9, \off(%r8)
	vmovsd	%xmm13, \off(%rcx)
.endm

spark_weno:
	testq	%rdi, %rdi
	jle	.Ldone
.Lloop:
	vmovsd	(%rdx), %xmm2
	vmovsd	k_one(%rip), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3

	WENO 0
	WENO 8
	WENO 16
	WENO 24
	WENO 32
	WENO 40
	WENO 48

	# density floor
	vmovsd	0(%rcx), %xmm4
	vmaxsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%rcx)
	vmovsd	0(%r8), %xmm4
	vmaxsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%r8)
	# pressure floor
	vmovsd	32(%rcx), %xmm4
	vmaxsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, 32(%rcx)
	vmovsd	32(%r8), %xmm4
	vmaxsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, 32(%r8)

	addq	$56, %rsi
	addq	$56, %rcx
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop
.Ldone:
	ret
	.size spark_weno, .-spark_weno

	.section .rodata
	.align 16
k_abs:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
k_c1312:	.double 1.0833333333333333
k_quarter:	.double 0.25
k_two:	.double 2.0
k_three:	.double 3.0
k_four:	.double 4.0
k_five:	.double 5.0
k_six:	.double 6.0
k_seven:	.double 7.0
k_eleven:	.double 11.0
k_one:	.double 1.0
k_eps:	.double 1e-36
k_p1:	.double 0.1
k_p3:	.double 0.3
k_p6:	.double 0.6

	.section .note.GNU-stack,"",@progbits
