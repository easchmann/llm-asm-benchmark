	.file	"hand_spark_weno.c"
	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	movq	$0, %rbx
	movq	%rdi, %rax
	vmovapd	%xmm0, %xmm4
	movq	%rcx, %rdi
	testq	%rax, %rax
	jle	.L1
	movq	%rdx, %r9
	leaq	0(,%rax,8), %r11
	subq	%rax, %r11
	movl	$0, %r10d
	movl	$56, %ecx
	vxorpd	%xmm14, %xmm14, %xmm14
	vmovsd	.LC7(%rip), %xmm13
	jmp	.L15
.L13:
	addq	$8, %r9
	addq	$56, %rcx
	cmpq	%r10, %r11
	je	.L1
.L15:
	vmovsd	(%r9), %xmm6
	vmovsd	%xmm6, -16(%rsp)
	addq	$7, %r10
	leaq	-56(%rcx), %rdx
	vsubsd	%xmm6, %xmm13, %xmm6
	vmovsd	%xmm6, -8(%rsp)
.L6:
	vmovsd	56(%rsi,%rdx), %xmm6
	vmovsd	112(%rsi,%rdx), %xmm15
	vmovsd	168(%rsi,%rdx), %xmm9
	vaddsd	%xmm6, %xmm6, %xmm0
	vmovsd	(%rsi,%rdx), %xmm7
	vsubsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm15, %xmm0, %xmm0
	vmulsd	.LC0(%rip), %xmm15, %xmm3
	vmulsd	.LC1(%rip), %xmm6, %xmm2
	vsubsd	%xmm2, %xmm7, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LC2(%rip), %xmm0, %xmm0
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC3(%rip), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm15, %xmm15, %xmm2
	vsubsd	%xmm2, %xmm6, %xmm2
	vaddsd	%xmm9, %xmm2, %xmm2
	vsubsd	%xmm9, %xmm6, %xmm5
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC2(%rip), %xmm2, %xmm2
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC3(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm9, %xmm9, %xmm5
	vsubsd	%xmm5, %xmm15, %xmm5
	vaddsd	224(%rsi,%rdx), %xmm5, %xmm5
	vmulsd	.LC1(%rip), %xmm9, %xmm7
	vsubsd	%xmm7, %xmm3, %xmm3
	vaddsd	224(%rsi,%rdx), %xmm3, %xmm3
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC2(%rip), %xmm5, %xmm5
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC3(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm3
	vmovapd	%xmm3, %xmm7
	vxorpd	.LC5(%rip), %xmm3, %xmm10
	vcmpltsd	%xmm14, %xmm3, %xmm3
	vblendvpd	%xmm3, %xmm10, %xmm7, %xmm3
	vaddsd	.LC6(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm3, %xmm0
	vaddsd	%xmm13, %xmm0, %xmm7
	vaddsd	.LC6(%rip), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm3, %xmm2
	vaddsd	.LC6(%rip), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm13, %xmm3, %xmm3
	vmovsd	.LC8(%rip), %xmm0
	vmovsd	%xmm7, -24(%rsp)
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	.LC9(%rip), %xmm2, %xmm2
	vmulsd	.LC10(%rip), %xmm3, %xmm10
	vaddsd	%xmm2, %xmm0, %xmm7
	vaddsd	%xmm10, %xmm7, %xmm7
	vdivsd	%xmm7, %xmm13, %xmm7
	vmulsd	.LC11(%rip), %xmm15, %xmm12
	vmulsd	.LC12(%rip), %xmm15, %xmm8
	vmovsd	%xmm8, -40(%rsp)
	vmovsd	.LC13(%rip), %xmm8
	vmulsd	%xmm8, %xmm15, %xmm11
	vmovsd	%xmm11, -32(%rsp)
	vmulsd	(%rsi,%rdx), %xmm8, %xmm11
	vmulsd	.LC14(%rip), %xmm6, %xmm5
	vaddsd	%xmm5, %xmm11, %xmm11
	vmovsd	%xmm12, -48(%rsp)
	vaddsd	%xmm12, %xmm11, %xmm11
	vmulsd	%xmm7, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm11, %xmm11
	vmovsd	.LC15(%rip), %xmm0
	vmulsd	%xmm0, %xmm6, %xmm12
	vaddsd	-40(%rsp), %xmm12, %xmm12
	vmulsd	%xmm8, %xmm9, %xmm5
	vaddsd	%xmm5, %xmm12, %xmm5
	vmulsd	%xmm7, %xmm2, %xmm12
	vmulsd	%xmm12, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm11, %xmm5
	vmulsd	.LC12(%rip), %xmm9, %xmm11
	vaddsd	-32(%rsp), %xmm11, %xmm11
	vmulsd	224(%rsi,%rdx), %xmm0, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	vmulsd	%xmm7, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm5, %xmm5
	vmulsd	-16(%rsp), %xmm5, %xmm5
	vmulsd	-8(%rsp), %xmm15, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm11
	vmovq	%xmm11, %rax
	vmovsd	.LC10(%rip), %xmm11
	vmulsd	-24(%rsp), %xmm11, %xmm10
	vmulsd	.LC8(%rip), %xmm3, %xmm3
	vaddsd	%xmm10, %xmm2, %xmm11
	vaddsd	%xmm3, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm13, %xmm11
	vmulsd	(%rsi,%rdx), %xmm0, %xmm5
	vmulsd	.LC12(%rip), %xmm6, %xmm12
	vaddsd	%xmm12, %xmm5, %xmm5
	vaddsd	-32(%rsp), %xmm5, %xmm5
	vmulsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm5, %xmm10
	vmulsd	%xmm8, %xmm6, %xmm6
	vaddsd	-40(%rsp), %xmm6, %xmm6
	vmulsd	%xmm0, %xmm9, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm0
	vmulsd	%xmm11, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm0
	vmulsd	.LC14(%rip), %xmm9, %xmm10
	vaddsd	-48(%rsp), %xmm10, %xmm10
	vmulsd	224(%rsi,%rdx), %xmm8, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10
	vmulsd	%xmm11, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmulsd	-16(%rsp), %xmm0, %xmm10
	vaddsd	%xmm10, %xmm7, %xmm10
	vmovq	%rax, %xmm6
	vsubsd	%xmm15, %xmm6, %xmm2
	vsubsd	%xmm10, %xmm15, %xmm0
	vmulsd	%xmm0, %xmm2, %xmm0
	vcmplesd	%xmm14, %xmm0, %xmm2
	vblendvpd	%xmm2, %xmm15, %xmm6, %xmm15
	vblendvpd	%xmm2, %xmm15, %xmm10, %xmm10
	vmovsd	%xmm15, (%r8,%rdx)
	vmovsd	%xmm10, (%rdi,%rdx)
	addq	$8, %rdx
	cmpq	%rcx, %rdx
	jne	.L6
	vcomisd	-56(%r8,%rcx), %xmm4
	jbe	.L7
	vmovsd	%xmm4, -56(%r8,%rcx)
.L7:
	vcomisd	-24(%r8,%rcx), %xmm1
	jbe	.L9
	vmovsd	%xmm1, -24(%r8,%rcx)
.L9:
	vcomisd	-56(%rdi,%rcx), %xmm4
	jbe	.L11
	vmovsd	%xmm4, -56(%rdi,%rcx)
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
	.long	-1431655765
	.long	-1074615638
	.align 8
.LC15:
	.long	1431655765
	.long	-1077586603
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
