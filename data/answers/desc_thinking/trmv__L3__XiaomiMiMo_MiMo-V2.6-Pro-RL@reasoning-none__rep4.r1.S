	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	movslq	%edi,%r8
	lea	(%rsi,%r8,8),%r11
	imul	%r8,%r8
	lea	(%rsi,%r8,8),%r9
	mov	$8,%r8
	.p2align 5
.Louter:
	xorpd	%xmm0,%xmm0
	mov	%rsi,%r10
	mov	%rdx,%rdi
	lea	(%rsi,%r8),%rax
	.p2align 4
.Linner:
	movsd	(%r10),%xmm1
	mulsd	(%rdi),%xmm1
	addsd	%xmm1,%xmm0
	add	$8,%r10
	add	$8,%rdi
	cmp	%rax,%r10
	jb	.Linner
	movsd	%xmm0,(%rcx)
	add	$8,%rcx
	add	%r11,%rsi
	add	$8,%r8
	cmp	%r9,%rsi
	jb	.Louter
	ret
	.size	trmv, .-trmv
