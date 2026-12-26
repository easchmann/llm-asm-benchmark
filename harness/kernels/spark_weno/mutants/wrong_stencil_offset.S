	.file	"hand_spark_weno.c"
	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	movq	%rdi, %rax
	vmovapd	%xmm0, %xmm2
	movq	%rcx, %rdi
	testq	%rax, %rax
	jle	.L1
	movq	%rdx, %r9
	leaq	0(,%rax,8), %r11
	subq	%rax, %r11
	movl	$0, %r10d
	movl	$56, %ecx
	vxorpd	%xmm12, %xmm12, %xmm12
	vmovsd	.LC7(%rip), %xmm11
	jmp	.L15
.L13:
	addq	$8, %r9
	addq	$56, %rcx
	cmpq	%r10, %r11
	je	.L1
.L15:
	vmovsd	(%r9), %xmm5
	vmovsd	%xmm5, -16(%rsp)
	addq	$7, %r10
	leaq	-56(%rcx), %rdx
	vsubsd	%xmm5, %xmm11, %xmm5
	vmovsd	%xmm5, -8(%rsp)
.L6:
	vmovsd	56(%rsi,%rdx), %xmm4
	vmovsd	112(%rsi,%rdx), %xmm13
	vmovsd	168(%rsi,%rdx), %xmm5
	vaddsd	%xmm4, %xmm4, %xmm6
	vmovsd	(%rsi,%rdx), %xmm7
	vsubsd	%xmm6, %xmm7, %xmm6
	vaddsd	%xmm13, %xmm6, %xmm6
	vmulsd	.LC0(%rip), %xmm13, %xmm3
	vmulsd	.LC1(%rip), %xmm4, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC2(%rip), %xmm6, %xmm6
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC3(%rip), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6
	vaddsd	%xmm13, %xmm13, %xmm0
	vsubsd	%xmm0, %xmm4, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vsubsd	%xmm5, %xmm4, %xmm7
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC2(%rip), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.LC3(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm5, %xmm7
	vsubsd	%xmm7, %xmm13, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vmulsd	.LC1(%rip), %xmm5, %xmm8
	vsubsd	%xmm8, %xmm3, %xmm3
	vaddsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.LC2(%rip), %xmm7, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC3(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm3
	vmovapd	%xmm3, %xmm8
	vxorpd	.LC5(%rip), %xmm3, %xmm9
	vcmpltsd	%xmm12, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm9, %xmm8, %xmm3
	vaddsd	.LC6(%rip), %xmm6, %xmm6
	vdivsd	%xmm6, %xmm3, %xmm6
	vaddsd	%xmm11, %xmm6, %xmm14
	vaddsd	.LC6(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm3, %xmm0
	vaddsd	.LC6(%rip), %xmm7, %xmm7
	vdivsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm11, %xmm3, %xmm3
	vmulsd	.LC8(%rip), %xmm14, %xmm6
	vaddsd	%xmm11, %xmm0, %xmm0
	vmulsd	.LC9(%rip), %xmm0, %xmm0
	vmulsd	.LC10(%rip), %xmm3, %xmm9
	vaddsd	%xmm0, %xmm6, %xmm7
	vaddsd	%xmm9, %xmm7, %xmm7
	vdivsd	%xmm7, %xmm11, %xmm7
	vmulsd	.LC11(%rip), %xmm13, %xmm15
	vmovsd	%xmm15, -48(%rsp)
	vmulsd	.LC12(%rip), %xmm13, %xmm8
	vmovsd	%xmm8, -40(%rsp)
	vmulsd	.LC13(%rip), %xmm5, %xmm10
	vmovsd	%xmm10, -32(%rsp)
	vmulsd	.LC13(%rip), %xmm13, %xmm15
	vmulsd	.LC14(%rip), %xmm5, %xmm8
	vmovsd	%xmm8, -24(%rsp)
	vmovsd	.LC13(%rip), %xmm10
	vmulsd	(%rsi,%rdx), %xmm10, %xmm8
	vmulsd	.LC15(%rip), %xmm4, %xmm10
	vaddsd	%xmm10, %xmm8, %xmm8
	vaddsd	-48(%rsp), %xmm8, %xmm8
	vmulsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm8, %xmm8
	vmulsd	.LC14(%rip), %xmm4, %xmm6
	vaddsd	-40(%rsp), %xmm6, %xmm6
	vaddsd	-32(%rsp), %xmm6, %xmm6
	vmulsd	%xmm7, %xmm0, %xmm10
	vmulsd	%xmm10, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm8, %xmm6
	vmulsd	.LC12(%rip), %xmm5, %xmm8
	vaddsd	%xmm15, %xmm8, %xmm8
	vaddsd	-24(%rsp), %xmm8, %xmm8
	vmulsd	%xmm7, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmulsd	-16(%rsp), %xmm6, %xmm10
	vmulsd	-8(%rsp), %xmm13, %xmm7
	vaddsd	%xmm7, %xmm10, %xmm10
	vmulsd	.LC10(%rip), %xmm14, %xmm8
	vmulsd	.LC8(%rip), %xmm3, %xmm3
	vaddsd	%xmm8, %xmm0, %xmm9
	vaddsd	%xmm3, %xmm9, %xmm9
	vdivsd	%xmm9, %xmm11, %xmm9
	vmovsd	.LC14(%rip), %xmm6
	vmulsd	(%rsi,%rdx), %xmm6, %xmm6
	vmulsd	.LC12(%rip), %xmm4, %xmm14
	vaddsd	%xmm14, %xmm6, %xmm6
	vaddsd	%xmm15, %xmm6, %xmm6
	vmulsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm6, %xmm6
	vmulsd	.LC13(%rip), %xmm4, %xmm4
	vaddsd	-40(%rsp), %xmm4, %xmm4
	vaddsd	-24(%rsp), %xmm4, %xmm4
	vmulsd	%xmm9, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm4
	vmulsd	.LC15(%rip), %xmm5, %xmm8
	vaddsd	-48(%rsp), %xmm8, %xmm8
	vaddsd	-32(%rsp), %xmm8, %xmm8
	vmulsd	%xmm9, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	vmulsd	-16(%rsp), %xmm4, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm8
	vsubsd	%xmm13, %xmm10, %xmm3
	vsubsd	%xmm8, %xmm13, %xmm0
	vmulsd	%xmm0, %xmm3, %xmm0
	vcmplesd	%xmm12, %xmm0, %xmm3
	vblendvpd	%xmm3, %xmm13, %xmm10, %xmm13
	vblendvpd	%xmm3, %xmm13, %xmm8, %xmm8
	vmovsd	%xmm13, (%r8,%rdx)
	vmovsd	%xmm8, (%rdi,%rdx)
	addq	$8, %rdx
	cmpq	%rcx, %rdx
	jne	.L6
	vcomisd	-56(%r8,%rcx), %xmm2
	jbe	.L7
	vmovsd	%xmm2, -56(%r8,%rcx)
.L7:
	vcomisd	-24(%r8,%rcx), %xmm1
	jbe	.L9
	vmovsd	%xmm1, -24(%r8,%rcx)
.L9:
	vcomisd	-56(%rdi,%rcx), %xmm2
	jbe	.L11
	vmovsd	%xmm2, -56(%rdi,%rcx)
.L11:
	vcomisd	-24(%rdi,%rcx), %xmm1
	jbe	.L13
	vmovsd	%xmm1, -24(%rdi,%rcx)
	jmp	.L13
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
	.long	1431655765
	.long	-1077586603
	.align 8
.LC15:
	.long	-1431655765
	.long	-1074615638
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
