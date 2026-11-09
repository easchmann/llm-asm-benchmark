	.file	"hand_spark_cfldt.c"
	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	vmovsd	.LC1(%rip), %xmm6
	vdivsd	%xmm0, %xmm6, %xmm6
	testq	%rdi, %rdi
	jle	.L7
	movq	%rsi, %rax
	leaq	0(,%rdi,8), %rdx
	subq	%rdi, %rdx
	leaq	(%rsi,%rdx,8), %rcx
	vxorpd	%xmm4, %xmm4, %xmm4
	vmovapd	%xmm4, %xmm0
	vmovq	.LC2(%rip), %xmm7
.L6:
	vmovsd	8(%rax), %xmm3
	vmovapd	%xmm3, %xmm2
	vxorpd	%xmm7, %xmm3, %xmm5
	vcmpltsd	%xmm0, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm5, %xmm2, %xmm3
	vmovsd	40(%rax), %xmm2
	vmulsd	32(%rax), %xmm2, %xmm2
	vdivsd	(%rax), %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm1, %xmm5
	vmulsd	%xmm4, %xmm1, %xmm3
	vcmpnltsd	%xmm5, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm4, %xmm2, %xmm4
	addq	$56, %rax
	cmpq	%rcx, %rax
	jne	.L6
.L2:
	vdivsd	%xmm4, %xmm1, %xmm0
	ret
.L7:
	vxorpd	%xmm4, %xmm4, %xmm4
	jmp	.L2
	.size	spark_cfldt, .-spark_cfldt
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1072693248
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC2:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
