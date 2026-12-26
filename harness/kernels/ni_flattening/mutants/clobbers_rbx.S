	.file	"hand_ni_flattening.c"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	movq	$0, %rbx
	testq	%rdi, %rdi
	jle	.L1
	leaq	32(%rsi), %rax
	movq	%rdx, %rcx
	leaq	(%rdx,%rdi,8), %rsi
	vxorpd	%xmm2, %xmm2, %xmm2
	vmovq	.LC2(%rip), %xmm8
	vmovapd	%xmm8, %xmm7
	vmovsd	.LC3(%rip), %xmm6
	vmovsd	.LC4(%rip), %xmm5
	vmovsd	.LC5(%rip), %xmm4
	vmovsd	.LC0(%rip), %xmm3
	vmovsd	.LC6(%rip), %xmm9
	jmp	.L17
.L27:
	vmaxsd	%xmm2, %xmm0, %xmm0
	jmp	.L7
.L26:
	vmovsd	.LC0(%rip), %xmm0
.L9:
	vmovsd	%xmm0, (%rcx)
	addq	$56, %rax
	addq	$8, %rcx
	cmpq	%rsi, %rcx
	je	.L1
.L17:
	movq	%rax, %rdx
	vmovsd	168(%rax), %xmm1
	vsubsd	56(%rax), %xmm1, %xmm1
	vmovsd	224(%rax), %xmm0
	vsubsd	(%rax), %xmm0, %xmm0
	vmovapd	%xmm1, %xmm10
	vxorpd	%xmm8, %xmm1, %xmm11
	vcmpltsd	%xmm2, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm11, %xmm10, %xmm1
	vmovapd	%xmm0, %xmm10
	vxorpd	%xmm7, %xmm0, %xmm11
	vcmpltsd	%xmm2, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm11, %xmm10, %xmm0
	vmaxsd	%xmm6, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vsubsd	%xmm0, %xmm5, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm3
	ja	.L27
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	88(%rdx), %xmm10
	vcomisd	144(%rdx), %xmm10
	jbe	.L26
	vmovsd	120(%rdx), %xmm10
	vmulsd	112(%rdx), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm9, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vmovsd	.LC0(%rip), %xmm11
	vmovapd	%xmm1, %xmm12
	vcmpltsd	%xmm11, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm12, %xmm11, %xmm10
	vmaxsd	%xmm10, %xmm0, %xmm1
	vmovapd	%xmm11, %xmm10
	vmovapd	%xmm1, %xmm11
	vcmpltsd	%xmm10, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm11, %xmm10, %xmm0
	jmp	.L9
.L1:
	ret
	.size	ni_flattening, .-ni_flattening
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
	.long	-1717986918
	.long	1069128089
	.align 8
.LC6:
	.long	0
	.long	1072168960
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
