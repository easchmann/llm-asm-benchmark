	.text
	.globl lu
	.type lu, @function
lu:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	vmovupd	.Lmask(%rip), %xmm7
	movq	%rdi, %r10
	shlq	$3, %r10            # row stride in bytes
	xorl	%r9d, %r9d          # info
	xorl	%r8d, %r8d          # k
	movq	%rsi, %r11          # &A[k][k]
.Lkloop:
	cmpq	%rdi, %r8
	jge	.Ldone
	# pivot search
	vmovsd	(%r11), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0
	movq	%r8, %rax
	leaq	1(%r8), %rcx
	leaq	(%r11,%r10), %r12
.Lps:
	cmpq	%rdi, %rcx
	jge	.Lpe
	vmovsd	(%r12), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1
	jbe	.Lpskip
	vmovapd	%xmm1, %xmm0
	movq	%rcx, %rax
.Lpskip:
	incq	%rcx
	addq	%r10, %r12
	jmp	.Lps
.Lpe:
	movq	%rax, (%rdx,%r8,8)
	vxorpd	%xmm2, %xmm2, %xmm2
	vucomisd %xmm2, %xmm0
	jne	.Lnz
	jp	.Lnz
	testq	%r9, %r9
	jnz	.Lelim
	leaq	1(%r8), %r9
	jmp	.Lelim
.Lnz:
	cmpq	%r8, %rax
	je	.Lnosw
	movq	%rax, %rbx
	imulq	%r10, %rbx
	addq	%rsi, %rbx          # &A[p][0]
	movq	%r8, %r13
	imulq	%r10, %r13
	addq	%rsi, %r13          # &A[k][0]
	xorl	%ecx, %ecx
.Lsw:
	cmpq	%rdi, %rcx
	jge	.Lnosw
	vmovsd	(%rbx,%rcx,8), %xmm1
	vmovsd	(%r13,%rcx,8), %xmm2
	vmovsd	%xmm2, (%rbx,%rcx,8)
	vmovsd	%xmm1, (%r13,%rcx,8)
	incq	%rcx
	jmp	.Lsw
.Lnosw:
	vmovsd	(%r11), %xmm0
	leaq	1(%r8), %rcx
	leaq	(%r11,%r10), %r12
.Ldv:
	cmpq	%rdi, %rcx
	jge	.Lelim
	vmovsd	(%r12), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12)
	incq	%rcx
	addq	%r10, %r12
	jmp	.Ldv
.Lelim:
	movq	%rdi, %r13
	subq	%r8, %r13
	decq	%r13                # remaining columns
	leaq	1(%r8), %rcx
	leaq	(%r11,%r10), %r12   # &A[i][k]
	leaq	8(%r11), %r14       # &A[k][k+1]
.Lei:
	cmpq	%rdi, %rcx
	jge	.Lenext
	vbroadcastsd (%r12), %ymm1
	leaq	8(%r12), %r15
	xorl	%ebx, %ebx
.Lvj:
	leaq	4(%rbx), %rax
	cmpq	%r13, %rax
	jg	.Lsj
	vmovupd	(%r14,%rbx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r15,%rbx,8), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15,%rbx,8)
	movq	%rax, %rbx
	jmp	.Lvj
.Lsj:
	cmpq	%r13, %rbx
	jge	.Lrowdone
	vmovsd	(%r14,%rbx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r15,%rbx,8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rbx,8)
	incq	%rbx
	jmp	.Lsj
.Lrowdone:
	incq	%rcx
	addq	%r10, %r12
	jmp	.Lei
.Lenext:
	leaq	8(%r10), %rax
	addq	%rax, %r11
	incq	%r8
	jmp	.Lkloop
.Ldone:
	movq	%r9, %rax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size lu, .-lu

	.section .rodata
	.align 16
.Lmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.section .note.GNU-stack,"",@progbits
