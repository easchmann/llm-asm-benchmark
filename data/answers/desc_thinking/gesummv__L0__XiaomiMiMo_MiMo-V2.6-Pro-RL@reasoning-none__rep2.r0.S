	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	endbr64
	testl	$1, %edi
	jnz	.L2
	movl	$2, %eax
	movl	$4, %ecx
	movq	%r9, %r10
	movq	72(%rsp), %r11
	movq	%r8, %r9
	movq	%rdx, %r8
	movl	$3, %edx
	salq	$3, %rcx
	.p2align 4,,10
	.p2align 3
.L5:
	movl	%edx, %r14d
	xorpd	%xmm1, %xmm1
	xorpd	%xmm2, %xmm2
	xorl	%r13d, %r13d
	xorpd	%xmm0, %xmm0
	xorpd	%xmm3, %xmm3
	negl	%r14d
	xorl	%r12d, %r12d
	leaq	6(%r14,%rax), %rdi
	movslq	%r14d, %r14
	leaq	(%r10,%r14,8), %r15
	leaq	(%r11,%r14,8), %r14
	movl	%edi, %r8d
	andl	$-2, %r8d
	leaq	(%r13,%r15,1), %rsi
	leaq	(%rcx,%r15,1), %rdi
	leaq	(%r13,%r14,1), %rdx
	leavq	(%rcx,%r14,1), %r9
	xorl	%r13d, %r13d
	.p2align 4,,10
	.p2align 3
.L4:
	movsd	(%rsi,%r13,8), %xmm4
	movsd	(%rdx,%r13,8), %xmm5
	mulsd	8(%rsi,%r13,8), %xmm2
	addsd	%xmm0, %xmm4
	addsd	%xmm1, %xmm5
	movsd	8(%rsi,%r13,8), %xmm0
	movsd	8(%rdx,%r13,8), %xmm1
	addq	$2, %r13
	mulsd	8(%rsi,%r13,8), %xmm3
	addsd	%xmm4, %xmm0
	addsd	%xmm5, %xmm1
	cmpl	%r13d, %r8d
	jne	.L4
.L3:
	mulsd	(%rdx,%r13,8), %xmm1
	mulsd	(%rsi,%r13,8), %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	(%r15,%r13,8), %xmm2
	addsd	%xmm1, %xmm2
	mulsd	(%r14,%r13,8), %xmm3
	addsd	%xmm2, %xmm3
	cmpl	%r13d, %edi
	jne	.L3
	mulsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, -16(%rsi,%r13,8)
	movsd	%xmm2, -16(%rdx,%r13,8)
	addq	%rcx, %rsi
	addq	%rcx, %rdx
	addq	%rcx, %r15
	addq	%rcx, %r14
	addq	%rax, %rcx
	addq	$2, %rbx
	cmpl	%eax, %r8d
	jne	.L4
.L7:
	movsd	(%rsi,%r13,8), %xmm4
	movsd	(%rdx,%r13,8), %xmm5
	addsd	%xmm2, %xmm4
	addsd	%xmm3, %xmm5
	mulsd	8(%rsi,%r13,8), %xmm0
	mulsd	8(%rdx,%r13,8), %xmm1
	addsd	%xmm4, %xmm0
	addsd	%xmm5, %xmm1
	cmpl	%r13d, %edi
	jne	.L3
.L2:
	movq	%r9, %r11
	xorl	%r10d, %r10d
	movsd	(%r11), %xmm3
	movsd	(%r9), %xmm4
	mulsd	(%r8), %xmm3
	addsd	%xmm0, %xmm4
	mulsd	(%r8), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -16(%rsi,%r13,8)
	movsd	%xmm3, -16(%rdx,%r13,8)
	addq	$1, %r10
	addq	$8, %r11
	cmpl	%r10d, %r13d
	jne	.L2
	movsd	(%r15,%r13,8), %xmm4
	movsd	(%r14,%r13,8), %xmm5
	addsd	%xmm2, %xmm4
	addsd	%xmm3, %xmm5
	mulsd	8(%r8,%r13,8), %xmm2
	mulsd	8(%r8,%r13,8), %xmm3
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm3
	cmpl	%r13d, %edi
	jne	.L3
	ret

	.globl	gesummv_a2
	.type	gesummv_a2, @function
gesummv_a2:
	endbr64
	testl	$1, %edi
	jnz	.L2
	vbroadcastsd	%xmm1, %ymm1
	vbroadcastsd	%xmm2, %ymm2
	xorl	%r10d, %r10d
	xorl	%r8d, %r8d
	movq	%rdx, %rcx
	vmovaps	%ymm1, %ymm3
	vmovaps	%ymm2, %ymm4
	vmovaps	%ymm3, %ymm5
	vmovaps	%ymm4, %ymm6
.L4:
	vpxor	%xmm7, %xmm7, %ymm7
	addq	$1, %r8
	vpxor	%xmm8, %xmm8, %ymm8
	vpxor	%xmm9, %xmm9, %ymm9
	vpxor	%xmm10, %xmm10, %ymm10
	vpxor	%xmm11, %xmm11, %ymm11
	vpxor	%xmm12, %xmm12, %ymm12
.L3:
	vmovupd	(%rcx), %ymm13
	vfmadd132pd	(%rsi), %ymm7, %ymm13
	vmovupd	(%rdx), %ymm14
	vfmadd132pd	(%r9), %ymm8, %ymm14
	vaddpd	(%rcx), %ymm7, %ymm7
	vfmadd132pd	8(%rsi), %ymm8, %ymm13
	vaddpd	(%rdx), %ymm8, %ymm8
	vfmadd132pd	8(%r9), %ymm10, %ymm14
	vaddpd	(%rcx,%rax), %ymm9, %ymm9
	vfmadd132pd	(%rsi,%rax), %ymm11, %ymm13
	vaddpd	(%rdx,%rax), %ymm10, %ymm10
	vfmadd132pd	(%r9,%rax), %ymm12, %ymm14
	vaddpd	8(%rcx), %ymm11, %ymm11
	vfmadd132pd	8(%rsi,%rax), %ymm7, %ymm13
	vaddpd	8(%rdx), %ymm7, %ymm7
	vfmadd132pd	8(%r9,%rax), %ymm8, %ymm14
	vaddpd	(%rcx,%rax,2), %ymm9, %ymm9
	vfmadd132pd	(%rsi,%rax,2), %ymm11, %ymm13
	vaddpd	(%rdx,%rax,2), %ymm11, %ymm11
	vfmadd132pd	(%r9,%rax,2), %ymm7, %ymm14
	vaddpd	8(%rcx,%rax,2), %ymm7, %ymm7
	vfmadd132pd	8(%rsi,%rax,2), %ymm9, %ymm13
	vaddpd	8(%rdx,%rax,2), %ymm9, %ymm9
	vaddpd	(%rcx,%rax,4), %ymm7, %ymm7
	vaddpd	(%rdx,%rax,4), %ymm7, %ymm7
	vfmadd132pd	(%rsi,%rax,4), %ymm11, %ymm13
	vfmadd132pd	(%r9,%rax,4), %ymm7, %ymm14
	vaddpd	8(%rcx,%rax,4), %ymm7, %ymm7
	vaddpd	8(%rdx,%rax,4), %ymm7, %ymm7
	vfmadd132pd	8(%rsi,%rax,4), %ymm9, %ymm13
	vfmadd132pd	8(%r9,%rax,4), %ymm7, %ymm14
	addq	%rax, %rcx
	addq	%rax, %rsi
	addq	%rax, %rdx
	addq	$3, %r10
	cmpl	%r8d, %r10d
	jne	.L3
	movq	%r11, %rcx
	movq	$4, %r8
.L2:
	vmovupd	(%rcx), %ymm15
	vfmadd132pd	(%rsi), %ymm8, %ymm15
	vaddpd	(%rcx), %ymm8, %ymm8
	vfmadd132pd	8(%rsi), %ymm8, %ymm13
	vaddpd	(%rdx), %ymm8, %ymm8
	vfmadd132pd	8(%r9), %ymm10, %ymm14
	vaddpd	(%rcx,%rax), %ymm9, %ymm9
	vfmadd132pd	(%rsi,%rax), %ymm11, %ymm13
	vaddpd	(%rdx,%rax), %ymm10, %ymm10
	vfmadd132pd	(%r9,%rax), %ymm12, %ymm14
	vaddpd	8(%rcx), %ymm11, %ymm11
	vfmadd132pd	8(%rsi,%rax), %ymm7, %ymm13
	vaddpd	8(%rdx), %ymm7, %ymm7
	vfmadd132pd	8(%r9,%rax), %ymm8, %ymm14
	vaddpd	(%rcx,%rax,2), %ymm9, %ymm9
	vfmadd132pd	(%rsi,%rax,2), %ymm11, %ymm13
	vaddpd	(%rdx,%rax,2), %ymm11, %ymm11
	vfmadd132pd	(%r9,%rax,2), %ymm7, %ymm14
	vaddpd	8(%rcx,%rax,2), %ymm7, %ymm7
	vfmadd132pd	8(%rsi,%rax,2), %ymm9, %ymm13
	vaddpd	8(%rdx,%rax,2), %ymm9, %ymm9
	addq	%rax, %rcx
	addq	%rax, %rsi
	addq	%rax, %rdx
	addq	$3, %r10
	cmpl	%r8d, %r10d
	jne	.L2
	ret

	.globl	gesummv_a3
	.type	gesummv_a3, @function
gesummv_a3:
	endbr64
	testl	$1, %edi
	jnz	.L2
	vbroadcastsd	%xmm1, %ymm0
	vbroadcastsd	%xmm2, %ymm1
	xorl	%r9d, %r9d
	xorl	%r8d, %r8d
	movq	%rdx, %rcx
.L4:
	vpxor	%xmm2, %xmm2, %ymm2
	addq	$1, %r8
	vpxor	%xmm3, %xmm3, %ymm3
	vpxor	%xmm4, %xmm4, %ymm4
	vpxor	%xmm5, %xmm5, %ymm5
.L3:
	vmovapd	(%rcx), %ymm6
	vmovapd	(%rsi), %ymm7
	vmovapd	(%rdx), %ymm8
	vfmadd231pd	(%rsi), %ymm6, %ymm2
	vfmadd231pd	(%r9), %ymm6, %ymm8
	vfmadd132pd	(%r10), %ymm2, %ymm7
	vfmadd231pd	(%r10), %ymm6, %ymm2
	vfmadd132pd	(%r10,%rax), %ymm2, %ymm7
	vfmadd231pd	(%r10,%rax), %ymm6, %ymm2
	vfmadd132pd	(%r10,%rax,2), %ymm2, %ymm7
	vfmadd231pd	(%r10,%rax,2), %ymm6, %ymm2
	vfmadd132pd	(%r10,%rax,4), %ymm2, %ymm7
	vfmadd231pd	(%r10,%rax,4), %ymm6, %ymm2
	addq	%rax, %rcx
	addq	%rax, %rsi
	addq	%rax, %r10
	addq	$2, %r9
	cmpl	%r8d, %r9d
	jne	.L3
	vbroadcastsd	(%rdx), %ymm4
	vfmadd132pd	(%rsi), %ymm4, %ymm0
	vfmadd231pd	(%r9), %ymm6, %ymm0
	vfmadd132pd	(%rdx), %ymm4, %ymm0
	vfmadd231pd	(%rdx,%rax), %ymm6, %ymm0
	vfmadd132pd	(%r11), %ymm0, %ymm8
	vfmadd231pd	(%r11,%rax), %ymm6, %ymm0
	vfmadd132pd	(%r11,%rax,2), %ymm0, %ymm8
	vfmadd231pd	(%r11,%rax,2), %ymm6, %ymm0
	vfmadd132pd	(%r11,%rax,4), %ymm0, %ymm8
	vfmadd231pd	(%r11,%rax,4), %ymm6, %ymm0
	addq	%rax, %rdx
	addq	%rax, %rsi
	addq	%rax, %r11
	addq	$2, %r9
	cmpl	%r8d, %r9d
	jne	.L2
	ret

	.section	.note.GNU-stack,"",@progbits
	.ident	"GCC"
	.section	.note.GNU-stack,"",@progbits
