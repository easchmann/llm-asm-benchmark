# mutant (held-out class "larger sizes"): the per-face values go into a static scratch array of 1026 entries
# that wraps around, so pencils longer than 1024 cells reuse stale entries
	.file	"scratch_1026.c"
	.text
	.p2align 4
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	movq	%rdi, %r8
	movq	%rdx, %rdi
	cmpq	$-1, %r8
	jl	.L31
	vmovsd	64(%rsi), %xmm14
	vmovsd	120(%rsi), %xmm13
	leaq	32(%rsi), %rcx
	leaq	1(%r8), %r10
	vmovq	.LC2(%rip), %xmm4
	vmovsd	88(%rsi), %xmm1
	movabsq	$-35958565445827585, %r9
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovsd	144(%rsi), %xmm12
	vmovsd	200(%rsi), %xmm10
	movq	$-1, %rsi
	vmovsd	.LC3(%rip), %xmm8
	vmovsd	.LC4(%rip), %xmm7
	vmovapd	%xmm4, %xmm5
	vmovsd	.LC5(%rip), %xmm6
	vmovsd	.LC0(%rip), %xmm2
	jmp	.L15
	.p2align 4,,10
	.p2align 3
.L35:
	vmulsd	120(%rcx), %xmm12, %xmm14
	vmovsd	.LC6(%rip), %xmm9
	vdivsd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm9, %xmm1
	vaddsd	%xmm1, %xmm1, %xmm1
	vminsd	%xmm2, %xmm1, %xmm14
	vmaxsd	%xmm14, %xmm0, %xmm1
.L9:
	vmovsd	%xmm1, fbuf(,%rdx,8)
	addq	$56, %rcx
	vmovapd	%xmm12, %xmm1
	vmovapd	%xmm13, %xmm14
	vmovapd	%xmm15, %xmm12
	cmpq	%r10, %rsi
	je	.L33
	vmovapd	%xmm11, %xmm13
.L15:
	vsubsd	%xmm1, %xmm10, %xmm1
	vmovapd	%xmm10, %xmm15
	vmovsd	224(%rcx), %xmm10
	vsubsd	(%rcx), %xmm10, %xmm0
	addq	$1, %rsi
	movq	%rsi, %rax
	vmovapd	%xmm1, %xmm11
	mulq	%r9
	vxorpd	%xmm4, %xmm1, %xmm9
	vcmpltsd	%xmm3, %xmm1, %xmm1
	shrq	$10, %rdx
	vblendvpd	%xmm1, %xmm9, %xmm11, %xmm1
	vmovapd	%xmm0, %xmm11
	vxorpd	%xmm5, %xmm0, %xmm9
	movq	%rdx, %rax
	vcmpltsd	%xmm3, %xmm0, %xmm0
	salq	$9, %rax
	addq	%rdx, %rax
	movq	%rsi, %rdx
	addq	%rax, %rax
	vblendvpd	%xmm0, %xmm9, %xmm11, %xmm0
	subq	%rax, %rdx
	vmaxsd	%xmm8, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm1, %xmm0
	vsubsd	%xmm0, %xmm7, %xmm0
	vdivsd	%xmm6, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm2
	ja	.L34
	vmovapd	%xmm2, %xmm0
.L7:
	vmovsd	144(%rcx), %xmm11
	vcomisd	%xmm11, %xmm14
	ja	.L35
	vmovapd	%xmm2, %xmm1
	jmp	.L9
	.p2align 4,,10
	.p2align 3
.L34:
	vmaxsd	%xmm3, %xmm0, %xmm0
	jmp	.L7
	.p2align 4,,10
	.p2align 3
.L33:
	testq	%r8, %r8
	jle	.L31
	addq	$2, %r8
	movl	$2, %esi
	movabsq	$-35958565445827585, %r9
	.p2align 4
	.p2align 3
.L17:
	leaq	-3(%rsi), %rcx
	vmovapd	%xmm2, %xmm0
.L16:
	addq	$1, %rcx
	movq	%rcx, %rax
	mulq	%r9
	shrq	$10, %rdx
	movq	%rdx, %rax
	salq	$9, %rax
	addq	%rdx, %rax
	movq	%rcx, %rdx
	addq	%rax, %rax
	subq	%rax, %rdx
	vminsd	fbuf(,%rdx,8), %xmm0, %xmm0
	cmpq	%rsi, %rcx
	jne	.L16
	vmovsd	%xmm0, -16(%rdi,%rsi,8)
	addq	$1, %rsi
	cmpq	%rsi, %r8
	jne	.L17
.L31:
	ret
	.size	spark_flattening, .-spark_flattening
	.local	fbuf
	.comm	fbuf,8208,32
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
