	.file	"hand_spark_cfldt.c"
	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	movq	$0, %rbx
	vmovsd	.LC2(%rip), %xmm6
	vdivsd	%xmm0, %xmm6, %xmm6
	testq	%rdi, %rdi
	jle	.L8
	movq	%rsi, %rax
	leaq	0(,%rdi,8), %rdx
	subq	%rdi, %rdx
	leaq	(%rsi,%rdx,8), %rcx
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovapd	%xmm3, %xmm4
	vmovq	.LC3(%rip), %xmm7
.L6:
	vmovsd	8(%rax), %xmm2
	vmovapd	%xmm2, %xmm0
	vxorpd	%xmm7, %xmm2, %xmm5
	vcmpltsd	%xmm4, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm5, %xmm0, %xmm2
	vmovsd	40(%rax), %xmm0
	vmulsd	32(%rax), %xmm0, %xmm0
	vdivsd	(%rax), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm1, %xmm5
	vmulsd	%xmm3, %xmm1, %xmm2
	vcmpnltsd	%xmm5, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm3, %xmm0, %xmm3
	addq	$56, %rax
	cmpq	%rcx, %rax
	jne	.L6
	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd	%xmm0, %xmm3
	jp	.L12
	vmovsd	.LC1(%rip), %xmm0
	je	.L1
.L12:
	vdivsd	%xmm3, %xmm1, %xmm0
	ret
.L8:
	vmovsd	.LC1(%rip), %xmm0
.L1:
	ret
	.size	spark_cfldt, .-spark_cfldt
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	-1
	.long	2146435071
	.align 8
.LC2:
	.long	0
	.long	1072693248
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC3:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
