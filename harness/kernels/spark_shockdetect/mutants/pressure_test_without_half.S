	.file	"hand_spark_shockdetect.c"
	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	vmovapd	%xmm0, %xmm2
	movq	%rdx, %r8
	testq	%rdi, %rdi
	jle	.L1
	leaq	168(%rsi), %rdx
	leaq	-1(%rdi), %rsi
	movq	$-1, %rcx
	vmovsd	.LC1(%rip), %xmm5
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovq	.LC3(%rip), %xmm4
	movl	$0, %edi
	vmovsd	.LC4(%rip), %xmm8
	vmovapd	%xmm4, %xmm7
	vmovapd	%xmm5, %xmm6
	jmp	.L10
.L16:
	movl	%edi, %eax
.L8:
	cltq
	movq	%rax, 8(%r8,%rcx,8)
	addq	$1, %rcx
	addq	$56, %rdx
	cmpq	%rsi, %rcx
	je	.L1
.L10:
	leaq	-168(%rdx), %rax
	vmovsd	.LC0(%rip), %xmm1
	vmovapd	%xmm1, %xmm9
.L5:
	vmovsd	32(%rax), %xmm10
	vmovsd	(%rax), %xmm12
	vmulsd	40(%rax), %xmm10, %xmm0
	vmaxsd	%xmm2, %xmm12, %xmm11
	vdivsd	%xmm11, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vminsd	%xmm10, %xmm9, %xmm9
	vminsd	%xmm0, %xmm1, %xmm1
	addq	$56, %rax
	cmpq	%rdx, %rax
	jne	.L5
	vmovsd	-24(%rdx), %xmm0
	vsubsd	-136(%rdx), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovapd	%xmm0, %xmm10
	vxorpd	%xmm4, %xmm0, %xmm11
	vcmpltsd	%xmm3, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm11, %xmm10, %xmm0
	vcomisd	%xmm9, %xmm0
	jb	.L16
	vmulsd	%xmm8, %xmm1, %xmm1
	vxorpd	%xmm7, %xmm1, %xmm1
	vmovsd	-48(%rdx), %xmm0
	vsubsd	-160(%rdx), %xmm0, %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm1
	setnb	%al
	movzbl	%al, %eax
	jmp	.L8
.L1:
	ret
	.size	spark_shockdetect, .-spark_shockdetect
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.long	-1
	.long	2146435071
	.align 8
.LC1:
	.long	0
	.long	1071644672
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC3:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.section	.rodata.cst8
	.align 8
.LC4:
	.long	-1717986918
	.long	1069128089
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
