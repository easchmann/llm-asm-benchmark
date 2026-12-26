	.file	"mm3.s"
	.globl	mm3
	.type	mm3, @function
	.text
	.section .rodata
	.align 8
.LLC0:
	.quad	1.0
	.align 8
.LLC1:
	.long	0, 0, 0, 0, 0, 0, 0, 0
	.align 8
.LLC2:
	.long	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
	.text
mm3:
.LFB0:
	endbr64
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax
	subq	$24, %rsp
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbx
	leaq	(%rdi, %rdi, 3), %r11
	movq	%r9, %rbp
	movq	%r10, %rax
	movq	%r11, %rdi
	movq	%rbx, %rsi
	imulq	%rax, %rdi
	leaq	(%rdi, %rsi), %rdi
	movq	%rbp, %rdx
	leaq	(%r12, %r13, 3), %rcx
	leaq	(%rax, %rdx, 3), %r8
	movq	%r15, %r11
	movq	%r14, %r10
	movq	%r8, %r9
	imulq	%r10, %r9
	leaq	(%r15, %r11, 3), %r11
	movq	%rax, %r8
	movq	%r10, %rcx
	imulq	%r11, %rcx
	leaq	(%rax, %r10, 3), %r11
	imulq	%r8, %r11
	leaq	(%r11, %rcx), %r11
	movq	%r12, %rax
	movq	%r13, %rdx
	imulq	%r14, %rdx
	leaq	(%r13, %r14), %rcx
	imulq	%r14, %rax
	imulq	%r15, %rcx
	imulq	%rax, %rdx
	imulq	%r12, %rcx
	addq	%rdx, %rcx
	leaq	(%rdx, %r12, 4), %rdx
	leaq	(%r13, %r14, 4), %r14
	leaq	(%rax, %r13, 4), %rax
	cmpq	$32, %rdx
	jl	.L2
	movq	$0, %rcx
	jmp	.L4
.L6:
	addq	$256, %rax
.L4:
	movq	%rcx, %rdx
	sarq	$5, %rdx
	movq	%rcx, %r8
	shlq	$5, %r8
	subq	%r8, %rcx
	cmpq	$16, %rdx
	jl	.L7
	movq	$0, %r8
	jmp	.L9
.L11:
	addq	$128, %r8
.L9:
	movq	%r8, %rcx
	movq	%rcx, %rdx
	shlq	$3, %rdx
	movq	%rdx, %r11
	addq	%r8, %r11
	addq	%r8, %r11
	cmpq	$8, %rcx
	jl	.L8
	movq	$0, %r11
	jmp	.L12
.L14:
	addq	$64, %r11
.L12:
	movq	%r11, %rbx
	movq	%rbx, %r10
	shlq	$3, %r10
	movq	%r10, %rcx
	addq	%rbx, %rcx
	addq	%rbx, %rcx
	movq	%r10, %rdx
	addq	%rbx, %rdx
	addq	%rbx, %rdx
	leaq	(%rax, %rdx), %rdx
	movq	%r11, %r8
	movq	%rbx, %r10
	movq	%r10, %r11
	shlq	$3, %r11
	movq	%r11, %r10
	addq	%rbx, %r10
	addq	%rbx, %r10
	leaq	(%rax, %r10), %r10
	movq	%rbp, %r11
	movq	%r14, %rax
	leaq	(%r11, %rax, 2), %rax
	leaq	(%r13, %r14, 2), %r11
	movq	%r14, %rax
	movq	%rbx, %rcx
.L15:
	vxorpd	%xmm0, %xmm0
	vxorpd	%xmm1, %xmm1
	vxorpd	%xmm2, %xmm2
	vxorpd	%xmm3, %xmm3
	vxorpd	%xmm4, %xmm4
	vxorpd	%xmm5, %xmm5
	vxorpd	%xmm6, %xmm6
	vxorpd	%xmm7, %xmm7
	movq	%rdx, %r11
	leaq	(%r11, %rax), %r11
.L16:
	movq	%r11, %r10
	leaq	(%r10, %r15), %r10
	movapd	(%r11), %xmm0
	movlpd	16(%r11), %xmm1
	shufpd	$214, %xmm1, %xmm1
	movlpd	32(%r11), %xmm2
	shufpd	$214, %xmm2, %xmm2
	movlpd	48(%r11), %xmm3
	shufpd	$214, %xmm3, %xmm3
	movlpd	64(%r11), %xmm4
	shufpd	$214, %xmm4, %xmm4
	movlpd	80(%r11), %xmm5
	shufpd	$214, %xmm5, %xmm5
	movlpd	96(%r11), %xmm6
	shufpd	$214, %xmm6, %xmm6
	movlpd	112(%r11), %xmm7
	shufpd	$214, %xmm7, %xmm7
	movapd	%xmm0, %xmm8
	movapd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	movapd	%xmm3, %xmm11
	movapd	%xmm4, %xmm12
	movapd	%xmm5, %xmm13
	movapd	%xmm6, %xmm14
	movapd	%xmm7, %xmm15
	movq	%r10, %rax
	leaq	(%rax, %r11), %rax
	leaq	(%rax, %r15), %rax
.L17:
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm8, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm9, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm10, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm11, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm12, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm13, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm14, %xmm0, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm0
	shufpd	$214, %xmm0, %xmm0
	vfmadd231pd	%xmm15, %xmm0, %xmm16
	addq	$16, %rax
	cmpq	%rcx, %rax
	jne	.L17
	movq	%rdx, %r11
	leaq	(%r11, %r11, 3), %r11
	leaq	(%r11, %rax), %r11
.L18:
	movapd	%xmm16, %xmm0
	shufpd	$170, %xmm0, %xmm0
	vextractf128	$1, %xmm16, %xmm1
	addq	$16, %r11
	movlpd	16(%r11), %xmm17
	movhpd	16(%r11), %xmm18
	vaddpd	%xmm0, %xmm17, %xmm17
	vaddpd	%xmm1, %xmm18, %xmm18
	movlpd	(%r11), %xmm17
	vaddpd	%xmm17, %xmm17, %xmm17
	movhpd	(%r11), %xmm17
	vaddpd	%xmm17, %xmm18, %xmm18
	movlpd	(%r11), %xmm17
	vaddpd	%xmm17, %xmm18, %xmm18
	cmpq	%rcx, %r11
	jne	.L18
	movq	%r14, %r11
	movq	%r12, %rax
	movq	%r13, %rcx
.L19:
	movq	%r11, %r10
	leaq	(%r10, %rax), %r10
	movq	%r10, %r11
	leaq	(%r11, %r15), %r11
	movapd	(%r10), %xmm0
	movlpd	16(%r10), %xmm1
	shufpd	$214, %xmm1, %xmm1
	movlpd	32(%r10), %xmm2
	shufpd	$214, %xmm2, %xmm2
	movlpd	48(%r10), %xmm3
	shufpd	$214, %xmm3, %xmm3
	movlpd	64(%r10), %xmm4
	shufpd	$214, %xmm4, %xmm4
	movlpd	80(%r10), %xmm5
	shufpd	$214, %xmm5, %xmm5
	movlpd	96(%r10), %xmm6
	shufpd	$214, %xmm6, %xmm6
	movlpd	112(%r10), %xmm7
	shufpd	$214, %xmm7, %xmm7
	movq	%r11, %rax
	leaq	(%rax, %r12), %rax
	leaq	(%rax, %r15), %rax
.L20:
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm0, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm1, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm2, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm3, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm4, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm5, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm6, %xmm8, %xmm16
	addq	$16, %rax
	movlpd	(%rax), %xmm8
	shufpd	$214, %xmm8, %xmm8
	vfmadd231pd	%xmm7, %xmm8, %xmm16
	addq	$16, %rax
	cmpq	%rcx, %rax
	jne	.L20
	movq	%rdx, %r11
	leaq	(%r11, %r11, 3), %r11
	leaq	(%r11, %rax), %r11
.L21:
	movapd	%xmm16, %xmm0
	shufpd	$170, %xmm0, %xmm0
	vextractf128	$1, %xmm16, %xmm1
	addq	$16, %r11
	movlpd	16(%r11), %xmm17
	movhpd	16(%r11), %xmm18
	vaddpd	%xmm0, %xmm17, %xmm17
	vaddpd	%xmm1, %xmm18, %xmm18
	movlpd	(%r11), %xmm17
	vaddpd	%xmm17, %xmm17, %xmm17
	movhpd	(%r11), %xmm17
	vaddpd	%xmm17, %xmm18, %xmm18
	movlpd	(%r11), %xmm17
	vaddpd	%xmm17, %xmm18, %xmm18
	cmpq	%rcx, %r11
	jne	.L21
	subq	$16, %r12
	movq	%rcx, %r12
	addq	$32, %rax
	cmpq	%rdx, %rax
	jle	.L6
.L22:
	addq	$16, %r12
	addq	$16, %r12
	addq	$16, %r12
	addq	$16, %r12
	addq	$16, %r12
	addq	$16, %r12
	addq	$16, %r12
	addq	$16, %r12
	movq	%r15, %rcx
	addq	$32, %rbp
	movq	%rcx, %rax
.L23:
	addq	$16, %rbx
	movq	%r12, %rcx
	addq	$32, %rax
	cmpq	%rdx, %rax
	jg	.L24
.L25:
	movq	%rax, %r11
	leaq	(%r11, %r15), %r11
	movq	%r11, %rax
	leaq	(%rax, %r12), %rax
.L26:
	movq	%r15, %rcx
	movq	%rbx, %r11
	addq	$16, %rbx
.L27:
	movsd	(%rax), %xmm0
	movq	%r12, %r8
	leaq	(%r11, %r8), %r11
.L28:
	mulsd	(%r11), %xmm0
	addq	$16, %r11
	cmpq	%rcx, %r11
	jne	.L28
	addq	$16, %rax
	cmpq	%r12, %rax
	jne	.L26
	addq	$16, %r12
	movq	%rcx, %r12
	cmpq	%r15, %rax
	jne	.L23
.L24:
	addq	$48, %rsp
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
.L29:
	addq	$16, %rax
	movq	%rcx, %r11
.L30:
	movsd	(%rax), %xmm0
	movq	%r12, %r8
	leaq	(%r11, %r8), %r11
.L31:
	mulsd	(%r11), %xmm0
	addq	$16, %r11
	cmpq	%rcx, %r11
	jne	.L31
	addq	$16, %rax
	cmpq	%r12, %rax
	jne	.L30
	addq	$16, %r12
	movq	%rcx, %r12
	cmpq	%r15, %rax
	jne	.L29
.L8:
.L7:
.L2:
	addq	$48, %rsp
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.cfi_endproc
.LFE0:
	.size	mm3, .-mm3
	.ident	"GCC: (Ubuntu 11.4.0-1ubuntu1~22.04) 11.4.0"
	.section	.note.GNU-stack,"",@progbits
