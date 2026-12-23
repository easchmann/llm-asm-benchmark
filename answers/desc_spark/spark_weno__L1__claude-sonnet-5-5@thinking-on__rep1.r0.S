	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	/* rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
	testq	%rdi, %rdi
	jle	.Ldone
.Lcell:
	vmovsd	(%rdx), %xmm2
	xorl	%eax, %eax
.Lvar:
	vmovsd	(%rsi,%rax), %xmm3
	vmovsd	56(%rsi,%rax), %xmm4
	vmovsd	112(%rsi,%rax), %xmm5
	vmovsd	168(%rsi,%rax), %xmm6
	vmovsd	224(%rsi,%rax), %xmm7
	/* b1 */
	vaddsd	%xmm4, %xmm4, %xmm8
	vsubsd	%xmm8, %xmm3, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	.Lc1312(%rip), %xmm9, %xmm9
	vmulsd	.Lc4(%rip), %xmm4, %xmm10
	vmulsd	.Lc3(%rip), %xmm5, %xmm11
	vsubsd	%xmm10, %xmm3, %xmm10
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm10, %xmm10
	vmulsd	.Lc14(%rip), %xmm10, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm8
	/* b2 */
	vaddsd	%xmm5, %xmm5, %xmm9
	vsubsd	%xmm9, %xmm4, %xmm10
	vaddsd	%xmm6, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm10, %xmm10
	vmulsd	.Lc1312(%rip), %xmm10, %xmm10
	vsubsd	%xmm6, %xmm4, %xmm11
	vmulsd	%xmm11, %xmm11, %xmm11
	vmulsd	.Lc14(%rip), %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm9
	/* b3 */
	vaddsd	%xmm6, %xmm6, %xmm10
	vsubsd	%xmm10, %xmm5, %xmm11
	vaddsd	%xmm7, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm11, %xmm11
	vmulsd	.Lc1312(%rip), %xmm11, %xmm11
	vmulsd	.Lc3(%rip), %xmm5, %xmm12
	vmulsd	.Lc4(%rip), %xmm6, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vaddsd	%xmm7, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	.Lc14(%rip), %xmm12, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm10
	/* tau */
	vsubsd	%xmm10, %xmm8, %xmm11
	vandpd	.Labs(%rip), %xmm11, %xmm11
	/* c1,c2,c3 */
	vaddsd	.Leps(%rip), %xmm8, %xmm8
	vdivsd	%xmm8, %xmm11, %xmm12
	vaddsd	.Lone(%rip), %xmm12, %xmm12
	vaddsd	.Leps(%rip), %xmm9, %xmm9
	vdivsd	%xmm9, %xmm11, %xmm13
	vaddsd	.Lone(%rip), %xmm13, %xmm13
	vaddsd	.Leps(%rip), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm11, %xmm14
	vaddsd	.Lone(%rip), %xmm14, %xmm14
	/* right weights */
	vmulsd	.Ld01(%rip), %xmm12, %xmm8
	vmulsd	.Ld06(%rip), %xmm13, %xmm9
	vmulsd	.Ld03(%rip), %xmm14, %xmm10
	vaddsd	%xmm9, %xmm8, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm8, %xmm8
	vdivsd	%xmm11, %xmm9, %xmm9
	vdivsd	%xmm11, %xmm10, %xmm10
	/* p1 = 2 s0 - 7 s1 + 11 s2 */
	vaddsd	%xmm3, %xmm3, %xmm11
	vmulsd	.Lc7(%rip), %xmm4, %xmm15
	vsubsd	%xmm15, %xmm11, %xmm11
	vmulsd	.Lc11(%rip), %xmm5, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vdivsd	.Lc6(%rip), %xmm11, %xmm11
	vmulsd	%xmm11, %xmm8, %xmm8
	/* p2 = -s1 + 5 s2 + 2 s3 */
	vmulsd	.Lc5(%rip), %xmm5, %xmm11
	vaddsd	%xmm6, %xmm6, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vsubsd	%xmm4, %xmm11, %xmm11
	vdivsd	.Lc6(%rip), %xmm11, %xmm11
	vmulsd	%xmm11, %xmm9, %xmm9
	/* p3 = 2 s2 + 5 s3 - s4 */
	vaddsd	%xmm5, %xmm5, %xmm11
	vmulsd	.Lc5(%rip), %xmm6, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vsubsd	%xmm7, %xmm11, %xmm11
	vdivsd	.Lc6(%rip), %xmm11, %xmm11
	vmulsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm10, %xmm8, %xmm8
	/* left weights */
	vmulsd	.Ld03(%rip), %xmm12, %xmm9
	vmulsd	.Ld06(%rip), %xmm13, %xmm10
	vmulsd	.Ld01(%rip), %xmm14, %xmm11
	vaddsd	%xmm10, %xmm9, %xmm15
	vaddsd	%xmm11, %xmm15, %xmm15
	vdivsd	%xmm15, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm10, %xmm10
	vdivsd	%xmm15, %xmm11, %xmm11
	/* l1 = -s0 + 5 s1 + 2 s2 */
	vmulsd	.Lc5(%rip), %xmm4, %xmm12
	vaddsd	%xmm5, %xmm5, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vsubsd	%xmm3, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm9, %xmm9
	/* l2 = 2 s1 + 5 s2 - s3 */
	vaddsd	%xmm4, %xmm4, %xmm12
	vmulsd	.Lc5(%rip), %xmm5, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vsubsd	%xmm6, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm10, %xmm10
	/* l3 = 11 s2 - 7 s3 + 2 s4 */
	vmulsd	.Lc11(%rip), %xmm5, %xmm12
	vmulsd	.Lc7(%rip), %xmm6, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vaddsd	%xmm7, %xmm7, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm11, %xmm11
	vaddsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm11, %xmm9, %xmm9
	/* flatten */
	vmovsd	.Lone(%rip), %xmm15
	vsubsd	%xmm2, %xmm15, %xmm15
	vmulsd	%xmm5, %xmm15, %xmm12
	vmulsd	%xmm2, %xmm8, %xmm8
	vaddsd	%xmm12, %xmm8, %xmm8
	vmulsd	%xmm2, %xmm9, %xmm9
	vaddsd	%xmm12, %xmm9, %xmm9
	/* monotonicity check */
	vsubsd	%xmm5, %xmm8, %xmm10
	vsubsd	%xmm9, %xmm5, %xmm11
	vmulsd	%xmm11, %xmm10, %xmm10
	vxorpd	%xmm12, %xmm12, %xmm12
	vcmplesd %xmm12, %xmm10, %xmm13
	vblendvpd %xmm13, %xmm5, %xmm8, %xmm8
	vblendvpd %xmm13, %xmm5, %xmm9, %xmm9
	/* floors */
	cmpq	$0, %rax
	jne	.Lnd
	vmaxsd	%xmm0, %xmm8, %xmm8
	vmaxsd	%xmm0, %xmm9, %xmm9
.Lnd:
	cmpq	$32, %rax
	jne	.Lnp
	vmaxsd	%xmm1, %xmm8, %xmm8
	vmaxsd	%xmm1, %xmm9, %xmm9
.Lnp:
	vmovsd	%xmm8, (%r8,%rax)
	vmovsd	%xmm9, (%rcx,%rax)
	addq	$8, %rax
	cmpq	$56, %rax
	jb	.Lvar
	addq	$56, %rsi
	addq	$56, %rcx
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lcell
.Ldone:
	ret
	.size spark_weno, .-spark_weno

	.section .rodata
	.balign 16
.Labs:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
.Lc1312: .double 1.0833333333333333
.Lc14:	.double 0.25
.Leps:	.double 1e-36
.Lone:	.double 1.0
.Ld01:	.double 0.1
.Ld06:	.double 0.6
.Ld03:	.double 0.3
.Lc3:	.double 3.0
.Lc4:	.double 4.0
.Lc5:	.double 5.0
.Lc6:	.double 6.0
.Lc7:	.double 7.0
.Lc11:	.double 11.0
	.section .note.GNU-stack,"",@progbits
