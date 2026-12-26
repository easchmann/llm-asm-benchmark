	.file	"hand_spark_weno.c"
	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	movq	%rdi, %rax
	testq	%rdi, %rdi
	jle	.L1
	movq	%rdx, %rdi
	leaq	0(,%rax,8), %r10
	subq	%rax, %r10
	movl	$0, %r9d
	movl	$56, %edx
	vmovsd	.LC7(%rip), %xmm13
	jmp	.L14
.L12:
	addq	$8, %rdi
	addq	$56, %rdx
	cmpq	%r9, %r10
	je	.L1
.L14:
	vmovsd	(%rdi), %xmm7
	vmovsd	%xmm7, -16(%rsp)
	addq	$7, %r9
	leaq	-56(%rdx), %rax
	vsubsd	%xmm7, %xmm13, %xmm5
	vmovsd	%xmm5, -8(%rsp)
.L5:
	vmovsd	56(%rsi,%rax), %xmm7
	vmovsd	112(%rsi,%rax), %xmm5
	vmovsd	168(%rsi,%rax), %xmm9
	vaddsd	%xmm7, %xmm7, %xmm4
	vmovsd	(%rsi,%rax), %xmm3
	vsubsd	%xmm4, %xmm3, %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	.LC0(%rip), %xmm5, %xmm3
	vmulsd	.LC1(%rip), %xmm7, %xmm2
	vmovsd	(%rsi,%rax), %xmm6
	vsubsd	%xmm2, %xmm6, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	.LC2(%rip), %xmm4, %xmm4
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC3(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm5, %xmm5, %xmm2
	vsubsd	%xmm2, %xmm7, %xmm2
	vaddsd	%xmm9, %xmm2, %xmm2
	vsubsd	%xmm9, %xmm7, %xmm6
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC2(%rip), %xmm2, %xmm2
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC3(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm9, %xmm9, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm6
	vaddsd	224(%rsi,%rax), %xmm6, %xmm6
	vmulsd	.LC1(%rip), %xmm9, %xmm8
	vsubsd	%xmm8, %xmm3, %xmm3
	vaddsd	224(%rsi,%rax), %xmm3, %xmm3
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC2(%rip), %xmm6, %xmm6
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC3(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm4, %xmm3
	vxorpd	%xmm10, %xmm10, %xmm10
	vmovapd	%xmm3, %xmm8
	vxorpd	.LC5(%rip), %xmm3, %xmm11
	vcmpltsd	%xmm10, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm11, %xmm8, %xmm3
	vaddsd	.LC6(%rip), %xmm4, %xmm4
	vdivsd	%xmm4, %xmm3, %xmm4
	vaddsd	%xmm13, %xmm4, %xmm4
	vaddsd	.LC6(%rip), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm3, %xmm2
	vaddsd	.LC6(%rip), %xmm6, %xmm6
	vdivsd	%xmm6, %xmm3, %xmm3
	vaddsd	%xmm13, %xmm3, %xmm3
	vmovsd	.LC8(%rip), %xmm6
	vmovsd	%xmm4, -24(%rsp)
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	.LC9(%rip), %xmm2, %xmm2
	vmulsd	.LC10(%rip), %xmm3, %xmm11
	vaddsd	%xmm2, %xmm6, %xmm4
	vaddsd	%xmm11, %xmm4, %xmm4
	vdivsd	%xmm4, %xmm13, %xmm4
	vmulsd	.LC11(%rip), %xmm5, %xmm15
	vmulsd	.LC12(%rip), %xmm5, %xmm10
	vmovsd	%xmm10, -32(%rsp)
	vmovsd	.LC13(%rip), %xmm8
	vmulsd	%xmm8, %xmm5, %xmm10
	vmulsd	(%rsi,%rax), %xmm8, %xmm14
	vmulsd	.LC14(%rip), %xmm7, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm14
	vmovsd	%xmm15, -40(%rsp)
	vaddsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm4, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm14, %xmm14
	vmovsd	.LC15(%rip), %xmm6
	vmulsd	%xmm6, %xmm7, %xmm15
	vaddsd	-32(%rsp), %xmm15, %xmm15
	vmulsd	%xmm8, %xmm9, %xmm12
	vaddsd	%xmm12, %xmm15, %xmm12
	vmulsd	%xmm4, %xmm2, %xmm15
	vmulsd	%xmm15, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm14, %xmm12
	vmulsd	.LC12(%rip), %xmm9, %xmm14
	vaddsd	%xmm10, %xmm14, %xmm14
	vmulsd	224(%rsi,%rax), %xmm6, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14
	vmulsd	%xmm4, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm12, %xmm12
	vmulsd	-16(%rsp), %xmm12, %xmm12
	vmulsd	-8(%rsp), %xmm5, %xmm5
	vmovsd	.LC10(%rip), %xmm14
	vmulsd	-24(%rsp), %xmm14, %xmm14
	vmulsd	.LC8(%rip), %xmm3, %xmm3
	vaddsd	%xmm14, %xmm2, %xmm11
	vaddsd	%xmm3, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm13, %xmm11
	vmulsd	(%rsi,%rax), %xmm6, %xmm4
	vmulsd	.LC12(%rip), %xmm7, %xmm15
	vaddsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm10, %xmm4, %xmm4
	vmulsd	%xmm11, %xmm14, %xmm14
	vmulsd	%xmm14, %xmm4, %xmm14
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	-32(%rsp), %xmm7, %xmm7
	vmulsd	%xmm6, %xmm9, %xmm6
	vaddsd	%xmm6, %xmm7, %xmm6
	vmulsd	%xmm11, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm14, %xmm6
	vmulsd	.LC14(%rip), %xmm9, %xmm2
	vaddsd	-40(%rsp), %xmm2, %xmm2
	vmulsd	224(%rsi,%rax), %xmm8, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm11, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6
	vmulsd	-16(%rsp), %xmm6, %xmm6
	vaddsd	%xmm5, %xmm12, %xmm12
	vmovsd	%xmm12, (%r8,%rax)
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax)
	addq	$8, %rax
	cmpq	%rdx, %rax
	jne	.L5
	vcomisd	-56(%r8,%rdx), %xmm0
	jbe	.L6
	vmovsd	%xmm0, -56(%r8,%rdx)
.L6:
	vcomisd	-24(%r8,%rdx), %xmm1
	jbe	.L8
	vmovsd	%xmm1, -24(%r8,%rdx)
.L8:
	vcomisd	-56(%rcx,%rdx), %xmm0
	jbe	.L10
	vmovsd	%xmm0, -56(%rcx,%rdx)
.L10:
	vcomisd	-24(%rcx,%rdx), %xmm1
	jbe	.L12
	vmovsd	%xmm1, -24(%rcx,%rdx)
	jmp	.L12
.L1:
	ret
	.size	spark_weno, .-spark_weno
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.long	0
	.long	1074266112
	.align 8
.LC1:
	.long	0
	.long	1074790400
	.align 8
.LC2:
	.long	1431655765
	.long	1072780629
	.align 8
.LC3:
	.long	0
	.long	1070596096
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC5:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.section	.rodata.cst8
	.align 8
.LC6:
	.long	-1825755534
	.long	947209348
	.align 8
.LC7:
	.long	0
	.long	1072693248
	.align 8
.LC8:
	.long	-1717986918
	.long	1069128089
	.align 8
.LC9:
	.long	858993459
	.long	1071854387
	.align 8
.LC10:
	.long	858993459
	.long	1070805811
	.align 8
.LC11:
	.long	1431655765
	.long	1073567061
	.align 8
.LC12:
	.long	-1431655765
	.long	1072343722
	.align 8
.LC13:
	.long	1431655765
	.long	1070945621
	.align 8
.LC14:
	.long	-1431655765
	.long	-1074615638
	.align 8
.LC15:
	.long	1431655765
	.long	-1077586603
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
