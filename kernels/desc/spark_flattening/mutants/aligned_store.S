# mutant (held-out class "alignment"): results are written four at a time with aligned stores (vmovapd)
	.file	"aligned_store.c"
	.text
	.p2align 4
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	pushq	%rbp
	movq	%rdx, %r9
	movq	%rsp, %rbp
	andq	$-32, %rsp
	testq	%rdi, %rdi
	jle	.L2
	vmovq	.LC2(%rip), %xmm4
	vmovsd	.LC0(%rip), %xmm3
	leaq	168(%rsi), %rdx
	xorl	%r8d, %r8d
	vmovsd	.LC3(%rip), %xmm8
	vmovsd	.LC4(%rip), %xmm7
	vxorpd	%xmm2, %xmm2, %xmm2
	vmovapd	%xmm4, %xmm5
	.p2align 4
	.p2align 3
.L17:
	vmovsd	-104(%rdx), %xmm14
	vmovsd	-48(%rdx), %xmm15
	movq	%r8, %rsi
	leaq	-168(%rdx), %rax
	vmovsd	-80(%rdx), %xmm1
	vmovsd	-24(%rdx), %xmm12
	addq	$1, %r8
	vmovapd	%xmm3, %xmm13
	vmovsd	32(%rdx), %xmm10
.L15:
	vsubsd	%xmm1, %xmm10, %xmm1
	vmovapd	%xmm10, %xmm9
	vmovsd	256(%rax), %xmm10
	vsubsd	32(%rax), %xmm10, %xmm0
	vmovapd	%xmm1, %xmm11
	vxorpd	%xmm4, %xmm1, %xmm6
	vcmpltsd	%xmm2, %xmm1, %xmm1
	vblendvpd	%xmm1, %xmm6, %xmm11, %xmm1
	vmovapd	%xmm0, %xmm11
	vxorpd	%xmm5, %xmm0, %xmm6
	vcmpltsd	%xmm2, %xmm0, %xmm0
	vblendvpd	%xmm0, %xmm6, %xmm11, %xmm0
	vmaxsd	%xmm8, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vdivsd	.LC5(%rip), %xmm0, %xmm0
	vcomisd	%xmm0, %xmm3
	ja	.L36
	vmovapd	%xmm3, %xmm0
.L7:
	vmovsd	176(%rax), %xmm11
	vcomisd	%xmm11, %xmm14
	jbe	.L32
	vmulsd	152(%rax), %xmm12, %xmm14
	vmovsd	.LC6(%rip), %xmm6
	vdivsd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm6, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vminsd	%xmm3, %xmm1, %xmm14
	vmaxsd	%xmm14, %xmm0, %xmm1
	vmovapd	%xmm1, %xmm0
.L9:
	vmovapd	%xmm12, %xmm1
	vminsd	%xmm0, %xmm13, %xmm13
	vmovapd	%xmm15, %xmm14
	addq	$56, %rax
	vmovapd	%xmm9, %xmm12
	cmpq	%rax, %rdx
	je	.L37
	vmovapd	%xmm11, %xmm15
	jmp	.L15
	.p2align 4,,10
	.p2align 3
.L32:
	vmovapd	%xmm3, %xmm0
	jmp	.L9
	.p2align 4,,10
	.p2align 3
.L36:
	vmaxsd	%xmm2, %xmm0, %xmm0
	jmp	.L7
	.p2align 4,,10
	.p2align 3
.L37:
	andl	$3, %esi
	vmovsd	%xmm13, -32(%rsp,%rsi,8)
	cmpq	$3, %rsi
	jne	.L16
	vmovapd	-32(%rsp), %ymm0
	vmovapd	%ymm0, -32(%r9,%r8,8)
.L16:
	addq	$56, %rdx
	cmpq	%r8, %rdi
	jne	.L17
	vzeroupper
.L2:
	movq	%rdi, %rax
	andq	$-4, %rax
	cmpq	%rax, %rdi
	jle	.L33
	.p2align 5
	.p2align 4
	.p2align 3
.L19:
	movq	%rax, %rdx
	andl	$3, %edx
	vmovsd	-32(%rsp,%rdx,8), %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	addq	$1, %rax
	cmpq	%rax, %rdi
	jne	.L19
.L33:
	leave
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
