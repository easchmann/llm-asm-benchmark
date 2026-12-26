	.file	"hand_ni_flattening.c"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi
	jle	.L1
	leaq	32(%rsi), %rax
	movq	%rdx, %rcx
	leaq	(%rdx,%rdi,8), %rsi
	vxorpd	%xmm2, %xmm2, %xmm2
	vmovq	.LC2(%rip), %xmm6
	vmovapd	%xmm6, %xmm5
	vmovsd	.LC3(%rip), %xmm10
	vmovsd	.LC4(%rip), %xmm9
	vmovsd	.LC5(%rip), %xmm8
	vmovsd	.LC0(%rip), %xmm4
	vmovapd	%xmm4, %xmm3
	vmovsd	.LC6(%rip), %xmm7
	jmp	.L17
.L23:
	vmovsd	.LC0(%rip), %xmm0
.L7:
	vmovsd	%xmm0, (%rcx)
	addq	$56, %rax
	addq	$8, %rcx
	cmpq	%rsi, %rcx
	je	.L1
.L17:
	vmovsd	168(%rax), %xmm0
	vsubsd	56(%rax), %xmm0, %xmm0
	vmovsd	224(%rax), %xmm1
	vsubsd	(%rax), %xmm1, %xmm1
	vmovapd	%xmm0, %xmm11
	vxorpd	%xmm6, %xmm0, %xmm12
	vcmpltsd	%xmm2, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm12, %xmm11, %xmm0
	vmovapd	%xmm1, %xmm11
	vxorpd	%xmm5, %xmm1, %xmm12
	vcmpltsd	%xmm2, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm12, %xmm11, %xmm1
	vmovsd	88(%rax), %xmm11
	vcomisd	144(%rax), %xmm11
	jbe	.L23
	vmaxsd	%xmm10, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1
	vsubsd	%xmm1, %xmm9, %xmm1
	vdivsd	%xmm8, %xmm1, %xmm1
	vcmpnltsd	%xmm4, %xmm1, %xmm11
	vblendvpd	%xmm11, %xmm3, %xmm1, %xmm11
	vmovapd	%xmm11, %xmm1
	vmovsd	120(%rax), %xmm11
	vmulsd	112(%rax), %xmm11, %xmm11
	vdivsd	%xmm11, %xmm0, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vaddsd	%xmm0, %xmm0, %xmm0
	vmovsd	.LC0(%rip), %xmm11
	vmovapd	%xmm0, %xmm13
	vcmpltsd	%xmm11, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm13, %xmm11, %xmm12
	vmaxsd	%xmm12, %xmm1, %xmm11
	vmovsd	.LC0(%rip), %xmm1
	vmovapd	%xmm11, %xmm12
	vcmpltsd	%xmm1, %xmm11, %xmm11
	vblendvpd	%xmm11, %xmm12, %xmm1, %xmm0
	jmp	.L7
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
