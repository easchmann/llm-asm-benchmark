	.file	"hand_spark_cfldt.c"
	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	vmovsd	.LC2(%rip), %xmm5
	vdivsd	%xmm0, %xmm5, %xmm5
	testq	%rdi, %rdi
	jle	.L6
	movq	%rsi, %rax
	leaq	0(,%rdi,8), %rdx
	subq	%rdi, %rdx
	leaq	(%rsi,%rdx,8), %rdx
	vxorpd	%xmm3, %xmm3, %xmm3
	.p2align 6
.L4:
	vmovsd	40(%rax), %xmm0
	vmulsd	32(%rax), %xmm0, %xmm0
	vdivsd	(%rax), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm1, %xmm4
	vmulsd	%xmm3, %xmm1, %xmm2
	vcmpnltsd	%xmm4, %xmm2, %xmm2
	vblendvpd	%xmm2, %xmm3, %xmm0, %xmm3
	addq	$56, %rax
	cmpq	%rdx, %rax
	jne	.L4
	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd	%xmm0, %xmm3
	jp	.L9
	vmovsd	.LC1(%rip), %xmm0
	je	.L1
.L9:
	vdivsd	%xmm3, %xmm1, %xmm0
	ret
.L6:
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
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
