	.file	"hand_spark_shockdetect.c"
	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	vmovapd	%xmm0, %xmm3
	testq	%rdi, %rdi
	jle	.L1
	leaq	8(%rsi), %rax
	movq	%rdx, %rcx
	leaq	(%rdx,%rdi,8), %rsi
	vmovsd	.LC2(%rip), %xmm7
	vmovsd	.LC1(%rip), %xmm6
	vxorpd	%xmm2, %xmm2, %xmm2
	vmovq	.LC0(%rip), %xmm5
	vmovapd	%xmm6, %xmm4
	movl	$0, %edi
	vmovapd	%xmm7, %xmm11
	vmovsd	.LC3(%rip), %xmm10
	vmovapd	%xmm5, %xmm9
	vmovapd	%xmm6, %xmm8
	jmp	.L3
.L11:
	vmovsd	48(%rdx), %xmm12
	vmulsd	88(%rdx), %xmm1, %xmm0
	vmaxsd	%xmm3, %xmm12, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vminsd	%xmm0, %xmm11, %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vxorpd	%xmm9, %xmm0, %xmm0
	vmovsd	112(%rdx), %xmm1
	vsubsd	(%rdx), %xmm1, %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm0
	setnb	%dl
	movzbl	%dl, %edx
.L4:
	movslq	%edx, %rdx
	movq	%rdx, (%rcx)
	addq	$56, %rax
	addq	$8, %rcx
	cmpq	%rsi, %rcx
	je	.L1
.L3:
	movq	%rax, %rdx
	vmovsd	80(%rax), %xmm1
	vminsd	%xmm1, %xmm7, %xmm12
	vmovsd	136(%rax), %xmm0
	vsubsd	24(%rax), %xmm0, %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vmovapd	%xmm0, %xmm13
	vxorpd	%xmm5, %xmm0, %xmm14
	vcmpltsd	%xmm2, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm14, %xmm13, %xmm0
	vmulsd	%xmm4, %xmm12, %xmm12
	vcomisd	%xmm12, %xmm0
	jnb	.L11
	movl	%edi, %edx
	jmp	.L4
.L1:
	ret
	.size	spark_shockdetect, .-spark_shockdetect
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC0:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1071644672
	.align 8
.LC2:
	.long	-1
	.long	2146435071
	.align 8
.LC3:
	.long	-1717986918
	.long	1069128089
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
