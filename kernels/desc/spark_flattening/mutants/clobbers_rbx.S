	.file	"hand_spark_flattening.c"
	.text
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	movq	$0, %rbx
	movq	%rdx, %r8
	testq	%rdi, %rdi
	jle	.L1
	leaq	168(%rsi), %rcx
	subq	$1, %rdi
	movq	$-1, %rsi
	vxorpd	%xmm2, %xmm2, %xmm2
	vmovq	.LC2(%rip), %xmm8
	vmovapd	%xmm8, %xmm7
	vmovsd	.LC0(%rip), %xmm9
	vmovapd	%xmm9, %xmm11
	vmovsd	.LC6(%rip), %xmm10
	jmp	.L14
.L26:
	vmaxsd	%xmm2, %xmm0, %xmm0
	jmp	.L7
.L24:
	vmovapd	%xmm11, %xmm0
.L9:
	vminsd	%xmm0, %xmm12, %xmm12
	addq	$56, %rax
	cmpq	%rcx, %rax
	je	.L25
.L13:
	movq	%rax, %rdx
	vmovsd	200(%rax), %xmm1
	vsubsd	88(%rax), %xmm1, %xmm1
	vmovsd	256(%rax), %xmm0
	vsubsd	32(%rax), %xmm0, %xmm0
	vmovapd	%xmm1, %xmm13
	vxorpd	%xmm8, %xmm1, %xmm14
	vcmpltsd	%xmm2, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm14, %xmm13, %xmm1
	vmovapd	%xmm0, %xmm13
	vxorpd	%xmm7, %xmm0, %xmm14
	vcmpltsd	%xmm2, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm14, %xmm13, %xmm0
	vmaxsd	%xmm6, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vsubsd	%xmm0, %xmm5, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm3
	ja	.L26
	vmovapd	%xmm9, %xmm0
.L7:
	vmovsd	64(%rdx), %xmm13
	vcomisd	176(%rdx), %xmm13
	jbe	.L24
	vmovsd	152(%rdx), %xmm13
	vmulsd	144(%rdx), %xmm13, %xmm13
	vdivsd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm10, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC0(%rip), %xmm15
	vmovapd	%xmm1, %xmm14
	vcmpltsd	%xmm15, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm14, %xmm15, %xmm13
	vmaxsd	%xmm13, %xmm0, %xmm0
	jmp	.L9
.L25:
	vmovsd	%xmm12, 8(%r8,%rsi,8)
	addq	$56, %rcx
	addq	$1, %rsi
	cmpq	%rdi, %rsi
	je	.L1
.L14:
	leaq	-168(%rcx), %rax
	vmovsd	.LC0(%rip), %xmm12
	vmovsd	.LC3(%rip), %xmm6
	vmovsd	.LC4(%rip), %xmm5
	vmovsd	.LC5(%rip), %xmm4
	vmovapd	%xmm12, %xmm3
	jmp	.L13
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
.LC2:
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
