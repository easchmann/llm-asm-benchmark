	.file	"hand_spark_flattening.c"
	.text
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	testq	%rdi, %rdi
	jle	.L1
	leaq	88(%rsi), %rax
	movq	%rdx, %rcx
	leaq	(%rdx,%rdi,8), %rsi
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovq	.LC1(%rip), %xmm7
	vmovapd	%xmm7, %xmm6
	vmovsd	.LC3(%rip), %xmm5
	vmovsd	.LC4(%rip), %xmm4
	vmovsd	.LC5(%rip), %xmm3
	vmovsd	.LC0(%rip), %xmm2
	vmovsd	.LC6(%rip), %xmm8
	jmp	.L3
.L21:
	vmaxsd	%xmm1, %xmm0, %xmm0
	jmp	.L6
.L19:
	vmovsd	.LC0(%rip), %xmm0
.L8:
	vmovsd	.LC0(%rip), %xmm9
	vminsd	%xmm0, %xmm9, %xmm9
	vmovsd	%xmm9, (%rcx)
	addq	$56, %rax
	addq	$8, %rcx
	cmpq	%rsi, %rcx
	je	.L1
.L3:
	movq	%rax, %rdx
	vmovsd	168(%rax), %xmm9
	vsubsd	56(%rax), %xmm9, %xmm9
	vmovsd	224(%rax), %xmm0
	vsubsd	(%rax), %xmm0, %xmm0
	vmovapd	%xmm9, %xmm10
	vxorpd	%xmm7, %xmm9, %xmm11
	vcmpltsd	%xmm1, %xmm9, %xmm9
	vblendvpd	%xmm9, %xmm11, %xmm10, %xmm9
	vmovapd	%xmm0, %xmm10
	vxorpd	%xmm6, %xmm0, %xmm11
	vcmpltsd	%xmm1, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm11, %xmm10, %xmm0
	vmaxsd	%xmm5, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm9, %xmm0
	vsubsd	%xmm0, %xmm4, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm2
	ja	.L21
	vmovsd	.LC0(%rip), %xmm0
.L6:
	vmovsd	32(%rdx), %xmm10
	vcomisd	144(%rdx), %xmm10
	jbe	.L19
	vmovsd	120(%rdx), %xmm10
	vmulsd	112(%rdx), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm9
	vaddsd	%xmm9, %xmm9, %xmm9
	vmovsd	.LC0(%rip), %xmm11
	vmovapd	%xmm9, %xmm12
	vcmpltsd	%xmm11, %xmm9, %xmm9
	vblendvpd	%xmm9, %xmm12, %xmm11, %xmm10
	vmaxsd	%xmm10, %xmm0, %xmm0
	jmp	.L8
.L1:
	ret
	.size	spark_flattening, .-spark_flattening
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.long	0
	.long	1072693248
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC1:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.section	.rodata.cst8
	.align 8
.LC3:
	.long	1322828606
	.long	727809917
	.align 8
.LC4:
	.long	858993459
	.long	1072378675
	.align 8
.LC5:
	.long	-1717986920
	.long	1069128089
	.align 8
.LC6:
	.long	0
	.long	1072168960
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
