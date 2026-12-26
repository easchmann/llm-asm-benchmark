	.file	"trmm.S"
	.globl	trmm
	.text
	.p2align	4
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movdqa	%xmm6, 40(%rsp)
	
	movq	%rdi, %r12
	movq	%rsi, %r13
	movsd	%xmm0, %xmm6
	movq	%rcx, %rbp       # A
	movq	%r8, %r15        # B
	movq	%r12, %rax
	shlq	$3, %rax
	movq	%r13, %rbx
	shlq	$3, %rbx
	
	movq	$0, %r14
.Louter:
	cmpq	%r12, %r14
	jge	.Ldone
	movq	$0, %r11
.Ljloop:
	cmpq	%r13, %r11
	jge	.Lnext_i
	movq	%r13, %r10
	subq	%r11, %r10
	cmpq	$4, %r10
	jl	.Ltail
	# base_Bi
	movq	%r14, %r9
	imulq	%rbx, %r9
	movq	%r11, %r10
	shlq	$3, %r10
	addq	%r15, %r9
	vmovupd	%ymm0, (%r9)
	vxorps	%ymm1, %ymm1
	movq	%r14, %r11
	addq	$1, %r11
	movq	%r12, %r10
	movq	%r14, %r8
	shlq	$3, %r8
	movq	%r14, %r10
.Lkloop:
	cmpq	%r12, %r11
	jge	.Lkdone
	movq	%r11, %rax
	imulq	%rax, %rax
	addq	%rbp, %rax
	addq	%r8, %rax
	vmovddup	%ymm2, (%rax)
	movq	%r11, %rax
	imulq	%rbx, %rax
	addq	%r15, %rax
	addq	%r10, %rax
	vmovupd	%ymm3, (%rax)
	vmulpd	%ymm2, %ymm2, %ymm3
	vaddpd	%ymm1, %ymm1, %ymm3
	addq	$1, %r11
	jmp	.Lkloop
.Lkdone:
	vaddpd	%ymm0, %ymm0, %ymm1
	vmulpd	%xmm6, %ymm0, %ymm0
	vmovupd	(%r9), %ymm0
	addq	$4, %r14
	jmp	.Ljloop
.Ltail:
.Ltail_j:
	cmpq	%r13, %r14
	jge	.Lnext_i
	movq	%r14, %rax
	imulq	%rbx, %rax
	movq	%r14, %rcx
	shlq	$3, %rcx
	addq	%r15, %rax
	movsd	%xmm0, (%rax)
	vxorps	%xmm1, %xmm1
	movq	%r14, %r11
	addq	$1, %r11
	movq	%r14, %r8
	shlq	$3, %r8
.Ltail_k:
	cmpq	%r12, %r11
	jge	.Ltail_kdone
	movq	%r11, %rax
	imulq	%rax, %rax
	addq	%rbp, %rax
	addq	%r8, %rax
	movsd	%xmm2, (%rax)
	movq	%r11, %rax
	imulq	%rbx, %rax
	addq	%r15, %rax
	addq	%rcx, %rax
	movsd	%xmm3, (%rax)
	mulsd	%xmm3, %xmm2, %xmm3
	addsd	%xmm1, %xmm1, %xmm3
	addq	$1, %r11
	jmp	.Ltail_k
.Ltail_kdone:
	addsd	%xmm0, %xmm0, %xmm1
	mulsd	%xmm6, %xmm0, %xmm0
	movsd	%xmm0, (%rax)
	addq	$1, %r14
	jmp	.Ltail_j
.Lnext_i:
	addq	$1, %r14
	jmp	.Louter
.Ldone:
	movdqa	40(%rsp), %xmm6
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
