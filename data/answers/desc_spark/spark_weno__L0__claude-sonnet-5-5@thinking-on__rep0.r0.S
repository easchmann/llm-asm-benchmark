	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	vmovapd %xmm0, %xmm14        # smalldens
	vmovapd %xmm1, %xmm15        # smallpres
	movq %rsi, %r9               # q cell pointer (cell i-2)
	movq %r8, %r10               # qp
	movq %rcx, %r11              # qm
	testq %rdi, %rdi
	jle .Ldone
.Lcell:
	vmovsd (%rdx), %xmm13        # f
	addq $8, %rdx
	movl $7, %eax
.Lvar:
	vmovsd (%r9), %xmm2
	vmovsd 56(%r9), %xmm3
	vmovsd 112(%r9), %xmm4
	vmovsd 168(%r9), %xmm5
	vmovsd 224(%r9), %xmm6
	# b1
	vmulsd c2(%rip), %xmm3, %xmm7
	vsubsd %xmm7, %xmm2, %xmm7
	vaddsd %xmm4, %xmm7, %xmm7
	vmulsd c4(%rip), %xmm3, %xmm8
	vsubsd %xmm8, %xmm2, %xmm8
	vmulsd c3(%rip), %xmm4, %xmm9
	vaddsd %xmm9, %xmm8, %xmm8
	vmulsd %xmm7, %xmm7, %xmm7
	vmulsd c1312(%rip), %xmm7, %xmm7
	vmulsd %xmm8, %xmm8, %xmm8
	vmulsd c025(%rip), %xmm8, %xmm8
	vaddsd %xmm8, %xmm7, %xmm9
	# b2
	vmulsd c2(%rip), %xmm4, %xmm7
	vsubsd %xmm7, %xmm3, %xmm7
	vaddsd %xmm5, %xmm7, %xmm7
	vsubsd %xmm5, %xmm3, %xmm8
	vmulsd %xmm7, %xmm7, %xmm7
	vmulsd c1312(%rip), %xmm7, %xmm7
	vmulsd %xmm8, %xmm8, %xmm8
	vmulsd c025(%rip), %xmm8, %xmm8
	vaddsd %xmm8, %xmm7, %xmm10
	# b3
	vmulsd c2(%rip), %xmm5, %xmm7
	vsubsd %xmm7, %xmm4, %xmm7
	vaddsd %xmm6, %xmm7, %xmm7
	vmulsd c3(%rip), %xmm4, %xmm8
	vmulsd c4(%rip), %xmm5, %xmm11
	vsubsd %xmm11, %xmm8, %xmm8
	vaddsd %xmm6, %xmm8, %xmm8
	vmulsd %xmm7, %xmm7, %xmm7
	vmulsd c1312(%rip), %xmm7, %xmm7
	vmulsd %xmm8, %xmm8, %xmm8
	vmulsd c025(%rip), %xmm8, %xmm8
	vaddsd %xmm8, %xmm7, %xmm11
	# tau
	vsubsd %xmm11, %xmm9, %xmm12
	vandpd absmask(%rip), %xmm12, %xmm12
	vaddsd eps(%rip), %xmm9, %xmm9
	vdivsd %xmm9, %xmm12, %xmm9
	vaddsd c1(%rip), %xmm9, %xmm9
	vaddsd eps(%rip), %xmm10, %xmm10
	vdivsd %xmm10, %xmm12, %xmm10
	vaddsd c1(%rip), %xmm10, %xmm10
	vaddsd eps(%rip), %xmm11, %xmm11
	vdivsd %xmm11, %xmm12, %xmm11
	vaddsd c1(%rip), %xmm11, %xmm11
	# up weights
	vmulsd c01(%rip), %xmm9, %xmm7
	vmulsd c06(%rip), %xmm10, %xmm8
	vmulsd c03(%rip), %xmm11, %xmm12
	vaddsd %xmm8, %xmm7, %xmm0
	vaddsd %xmm12, %xmm0, %xmm0
	vmovsd c1(%rip), %xmm1
	vdivsd %xmm0, %xmm1, %xmm0
	vmulsd %xmm7, %xmm0, %xmm7
	vmulsd %xmm8, %xmm0, %xmm8
	vmulsd %xmm12, %xmm0, %xmm12
	# poly1
	vmulsd c26(%rip), %xmm2, %xmm1
	vmulsd cm76(%rip), %xmm3, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1
	vmulsd c116(%rip), %xmm4, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1
	vmulsd %xmm1, %xmm7, %xmm7
	# poly2
	vmulsd cm16(%rip), %xmm3, %xmm1
	vmulsd c56(%rip), %xmm4, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1
	vmulsd c26(%rip), %xmm5, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1
	vmulsd %xmm1, %xmm8, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	# poly3
	vmulsd c26(%rip), %xmm4, %xmm1
	vmulsd c56(%rip), %xmm5, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1
	vmulsd cm16(%rip), %xmm6, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1
	vmulsd %xmm1, %xmm12, %xmm12
	vaddsd %xmm12, %xmm7, %xmm7
	# blend
	vmovsd c1(%rip), %xmm1
	vsubsd %xmm13, %xmm1, %xmm1
	vmulsd %xmm4, %xmm1, %xmm1
	vmulsd %xmm13, %xmm7, %xmm7
	vaddsd %xmm1, %xmm7, %xmm7
	# um weights
	vmulsd c03(%rip), %xmm9, %xmm8
	vmulsd c06(%rip), %xmm10, %xmm12
	vmulsd c01(%rip), %xmm11, %xmm0
	vaddsd %xmm12, %xmm8, %xmm9
	vaddsd %xmm0, %xmm9, %xmm9
	vmovsd c1(%rip), %xmm1
	vdivsd %xmm9, %xmm1, %xmm9
	vmulsd %xmm8, %xmm9, %xmm8
	vmulsd %xmm12, %xmm9, %xmm12
	vmulsd %xmm0, %xmm9, %xmm0
	# poly1'
	vmulsd cm16(%rip), %xmm2, %xmm1
	vmulsd c56(%rip), %xmm3, %xmm10
	vaddsd %xmm10, %xmm1, %xmm1
	vmulsd c26(%rip), %xmm4, %xmm10
	vaddsd %xmm10, %xmm1, %xmm1
	vmulsd %xmm1, %xmm8, %xmm8
	# poly2'
	vmulsd c26(%rip), %xmm3, %xmm1
	vmulsd c56(%rip), %xmm4, %xmm10
	vaddsd %xmm10, %xmm1, %xmm1
	vmulsd cm16(%rip), %xmm5, %xmm10
	vaddsd %xmm10, %xmm1, %xmm1
	vmulsd %xmm1, %xmm12, %xmm12
	vaddsd %xmm12, %xmm8, %xmm8
	# poly3'
	vmulsd c116(%rip), %xmm4, %xmm1
	vmulsd cm76(%rip), %xmm5, %xmm10
	vaddsd %xmm10, %xmm1, %xmm1
	vmulsd c26(%rip), %xmm6, %xmm10
	vaddsd %xmm10, %xmm1, %xmm1
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm8, %xmm8
	# blend
	vmovsd c1(%rip), %xmm1
	vsubsd %xmm13, %xmm1, %xmm1
	vmulsd %xmm4, %xmm1, %xmm1
	vmulsd %xmm13, %xmm8, %xmm8
	vaddsd %xmm1, %xmm8, %xmm8
	# monotonicity
	vsubsd %xmm4, %xmm7, %xmm1
	vsubsd %xmm8, %xmm4, %xmm10
	vmulsd %xmm10, %xmm1, %xmm1
	vxorpd %xmm11, %xmm11, %xmm11
	vucomisd %xmm1, %xmm11
	jb .Lstore
	vmovapd %xmm4, %xmm7
	vmovapd %xmm4, %xmm8
.Lstore:
	vmovsd %xmm7, (%r10)
	vmovsd %xmm8, (%r11)
	addq $8, %r9
	addq $8, %r10
	addq $8, %r11
	decl %eax
	jnz .Lvar
	# clamps
	vmovsd -56(%r10), %xmm0
	vmaxsd %xmm14, %xmm0, %xmm0
	vmovsd %xmm0, -56(%r10)
	vmovsd -24(%r10), %xmm0
	vmaxsd %xmm15, %xmm0, %xmm0
	vmovsd %xmm0, -24(%r10)
	vmovsd -56(%r11), %xmm0
	vmaxsd %xmm14, %xmm0, %xmm0
	vmovsd %xmm0, -56(%r11)
	vmovsd -24(%r11), %xmm0
	vmaxsd %xmm15, %xmm0, %xmm0
	vmovsd %xmm0, -24(%r11)
	decq %rdi
	jnz .Lcell
.Ldone:
	ret
	.size spark_weno, .-spark_weno

	.section .rodata
	.align 16
absmask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
	.align 8
c1:	.double 1.0
c2:	.double 2.0
c3:	.double 3.0
c4:	.double 4.0
c025:	.double 0.25
c1312:	.double 1.0833333333333333
eps:	.double 1e-36
c01:	.double 0.1
c03:	.double 0.3
c06:	.double 0.6
c26:	.double 0.33333333333333331
cm76:	.double -1.1666666666666667
c116:	.double 1.8333333333333333
c56:	.double 0.83333333333333337
cm16:	.double -0.16666666666666666
	.section .note.GNU-stack,"",@progbits
