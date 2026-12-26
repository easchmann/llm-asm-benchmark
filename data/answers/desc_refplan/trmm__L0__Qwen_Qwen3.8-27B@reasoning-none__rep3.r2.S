	.text
	.globl trmm
	.type trmm, @function
trmm:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rdi, %r13
	movq    %rsi, %rbx
	movq    %rbx, %r12
	andq    $-4, %r12
	vbroadcastss %xmm0, %ymm0
	movq    %r13, %rax
	salq    $3, %rax
	movq    %rax, %r14
	movl    $0, %r9d
.Louter:
	cmpq    %r13, %r9
	jae     .Ldone
	movq    %rbx, %rax
	imulq   %r9, %rax
	salq    $3, %rax
	leaq    (%rcx,%rax), %r8
	movq    %r9, %r11
	incq    %r11
	movq    %r9, %rax
	addq    %r13, %rax
	imulq   %r13, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%rdx,%rax), %r15
.Lkloop:
	cmpq    %r13, %r11
	jae     .Lscale
	vmovss  (%r15), %xmm2
	vbroadcastss %xmm2, %ymm2
	movq    %rbx, %rax
	imulq   %r11, %rax
	salq    $3, %rax
	leaq    (%rcx,%rax), %r10
	movq    $0, %rax
.Lkvec:
	cmpq    %r12, %rax
	jae     .Lkscale
	vmovups (%r10,%rax,8), %ymm3
	vmulps  %ymm2, %ymm3, %ymm3
	vaddps  (%r8,%rax,8), %ymm3, %ymm3
	vmovups %ymm3, (%r8,%rax,8)
	addq    $4, %rax
	jmp     .Lkvec
.Lkscale:
	movq    %r12, %rax
	cmpq    %rbx, %rax
	je      .Lknext
.Lkscal:
	vmovss  (%r10,%rax,8), %xmm3
	vmulss  %xmm2, %xmm3, %xmm3
	vaddss  (%r8,%rax,8), %xmm3, %xmm3
	movss   %xmm3, (%r8,%rax,8)
	addq    $1, %rax
	cmpq    %rbx, %rax
	jb      .Lkscal
.Lknext:
	addq    %r14, %r15
	incq    %r11
	jmp     .Lkloop
.Lscale:
	movq    $0, %rax
.Lsvec:
	cmpq    %r12, %rax
	jae     .Lsscale
	vmovups (%r8,%rax,8), %ymm3
	vmulps  %ymm0, %ymm3, %ymm3
	vmovups %ymm3, (%r8,%rax,8)
	addq    $4, %rax
	jmp     .Lsvec
.Lsscale:
	movq    %r12, %rax
	cmpq    %rbx, %rax
	je      .Lnext
.Lsscal:
	vmovss  (%r8,%rax,8), %xmm3
	vmulss  %xmm0, %xmm3, %xmm3
	movss   %xmm3, (%r8,%rax,8)
	addq    $1, %rax
	cmpq    %rbx, %rax
	jb      .Lsscal
.Lnext:
	incq    %r9
	jmp     .Louter
.Ldone:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret
	.size trmm, .-trmm
