.file	"ni_faceflux.c"
.text
.globl	ni_faceflux
.type	ni_faceflux, @function
ni_faceflux:
	endbr64
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$200, %rsp
	movq	%rdi, -104(%rbp)
	movq	%rsi, -112(%rbp)
	movq	%rdx, -120(%rbp)
	movl	%ecx, -124(%rbp)
	movsd	%xmm0, -136(%rbp)
	movsd	%xmm1, -144(%rbp)
	movq	16(%rbp), %rax
	movsd	%xmm2, -152(%rbp)
	movq	%rax, -160(%rbp)
	movq	24(%rbp), %rax
	movq	%rax, -168(%rbp)
	movq	32(%rbp), %rax
	movq	%rax, -176(%rbp)
	movq	-176(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -80(%rbp)
	movq	-176(%rbp), %rax
	movsd	8(%rax), %xmm0
	movsd	%xmm0, -72(%rbp)
	movq	-176(%rbp), %rax
	movsd	16(%rax), %xmm0
	movsd	%xmm0, -64(%rbp)
	movq	-176(%rbp), %rax
	movsd	24(%rax), %xmm0
	movsd	%xmm0, -56(%rbp)
	movq	-176(%rbp), %rax
	movsd	32(%rax), %xmm0
	movsd	%xmm0, -48(%rbp)
	movq	-176(%rbp), %rax
	movsd	40(%rax), %xmm0
	movsd	%xmm0, -40(%rbp)
	movq	-176(%rbp), %rax
	movsd	48(%rax), %xmm0
	movsd	%xmm0, -32(%rbp)
	movq	$ -1, -96(%rbp)
	jmp	.L8
.L12:
	movq	-96(%rbp), %rax
	movq	%rax, %rdi
	movq	-112(%rbp), %rax
	movq	%rax, %rsi
	movq	-144(%rbp), %rax
	movsd	%xmm0, -184(%rbp)
	movq	-152(%rbp), %rax
	movaps	-184(%rbp), %xmm2
	movq	%rax, %rdx
	leaq	-88(%rbp), %rcx
	call	reconstruct_local
	movq	-96(%rbp), %rax
	testq	%rax, %rax
	js	.L9
	movq	-96(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	movq	-168(%rbp), %rax
	addq	%rdx, %rax
	movq	%rax, -184(%rbp)
	movq	-184(%rbp), %rax
	movsd	-80(%rbp), %xmm0
	movsd	%xmm0, 32(%rax)
	movq	-184(%rbp), %rax
	movsd	-72(%rbp), %xmm0
	movsd	%xmm0, 40(%rax)
	movq	-184(%rbp), %rax
	movsd	-64(%rbp), %xmm0
	movsd	%xmm0, 48(%rax)
	movq	-184(%rbp), %rax
	movsd	-56(%rbp), %xmm0
	movsd	%xmm0, 56(%rax)
	movq	-184(%rbp), %rax
	movsd	-48(%rbp), %xmm0
	movsd	%xmm0, 64(%rax)
	movq	-184(%rbp), %rax
	movsd	-40(%rbp), %xmm0
	movsd	%xmm0, 72(%rax)
	movq	-184(%rbp), %rax
	movsd	-32(%rbp), %xmm0
	movsd	%xmm0, 80(%rax)
.L9:
	addq	$1, -96(%rbp)
.L8:
	movq	-104(%rbp), %rax
	movq	%rax, -184(%rbp)
	movq	-96(%rbp), %rax
	cmpq	-184(%rbp), %rax
	jle	.L12
	movq	-176(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -80(%rbp)
	movq	-176(%rbp), %rax
	movsd	8(%rax), %xmm0
	movsd	%xmm0, -72(%rbp)
	movq	-176(%rbp), %rax
	movsd	16(%rax), %xmm0
	movsd	%xmm0, -64(%rbp)
	movq	-176(%rbp), %rax
	movsd	24(%rax), %xmm0
	movsd	%xmm0, -56(%rbp)
	movq	-176(%rbp), %rax
	movsd	32(%rax), %xmm0
	movsd	%xmm0, -48(%rbp)
	movq	-176(%rbp), %rax
	movsd	40(%rax), %xmm0
	movsd	%xmm0, -40(%rbp)
	movq	-176(%rbp), %rax
	movsd	48(%rax), %xmm0
	movsd	%xmm0, -32(%rbp)
	nop
	addq	$200, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
