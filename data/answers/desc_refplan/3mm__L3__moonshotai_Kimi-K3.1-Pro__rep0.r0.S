	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* E = A * B: ni rows, nk inner dimension, nj columns. */
	movq	%rsi, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
	movq	%r9, %r13
	movq	56(%rsp), %r14
	movq	64(%rsp), %r12

.Lmm1_i:
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
	testq	%r10, %r10
	jz	.Lmm1_zero_scalar
.Lmm1_zero_vec:
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lmm1_zero_vec
.Lmm1_zero_scalar:
	cmpq	%rsi, %rax
	jae	.Lmm1_k_init
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.Lmm1_zero_scalar

.Lmm1_k_init:
	xorl	%ebp, %ebp
	movq	%r12, %r15
.Lmm1_k:
	vbroadcastsd	(%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
	testq	%r10, %r10
	jz	.Lmm1_scalar
.Lmm1_vec:
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lmm1_vec
.Lmm1_scalar:
	cmpq	%rsi, %rax
	jae	.Lmm1_k_next
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.Lmm1_scalar
.Lmm1_k_next:
	leaq	(%r15,%rsi,8), %r15
	incq	%rbp
	cmpq	%rdx, %rbp
	jb	.Lmm1_k

	leaq	(%r13,%rsi,8), %r13
	leaq	(%r14,%rdx,8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lmm1_i

	/* F = C * D: nj rows, nm inner dimension, nl columns. */
	movq	%rcx, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
	movq	72(%rsp), %r13
	movq	80(%rsp), %r14
	movq	88(%rsp), %r12

.Lmm2_i:
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
	testq	%r10, %r10
	jz	.Lmm2_zero_scalar
.Lmm2_zero_vec:
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lmm2_zero_vec
.Lmm2_zero_scalar:
	cmpq	%rcx, %rax
	jae	.Lmm2_k_init
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.Lmm2_zero_scalar

.Lmm2_k_init:
	xorl	%ebp, %ebp
	movq	%r12, %r15
.Lmm2_k:
	vbroadcastsd	(%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
	testq	%r10, %r10
	jz	.Lmm2_scalar
.Lmm2_vec:
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lmm2_vec
.Lmm2_scalar:
	cmpq	%rcx, %rax
	jae	.Lmm2_k_next
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.Lmm2_scalar
.Lmm2_k_next:
	leaq	(%r15,%rcx,8), %r15
	incq	%rbp
	cmpq	%r8, %rbp
	jb	.Lmm2_k

	leaq	(%r13,%rcx,8), %r13
	leaq	(%r14,%r8,8), %r14
	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lmm2_i

	/* G = E * F: ni rows, nj inner dimension, nl columns. */
	movq	%rcx, %r10
	andq	$-4, %r10
	xorl	%ebx, %ebx
	movq	96(%rsp), %r13
	movq	%r9, %r14
	movq	72(%rsp), %r12

.Lmm3_i:
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
	testq	%r10, %r10
	jz	.Lmm3_zero_scalar
.Lmm3_zero_vec:
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lmm3_zero_vec
.Lmm3_zero_scalar:
	cmpq	%rcx, %rax
	jae	.Lmm3_k_init
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.Lmm3_zero_scalar

.Lmm3_k_init:
	xorl	%ebp, %ebp
	movq	%r12, %r15
.Lmm3_k:
	vbroadcastsd	(%r14,%rbp,8), %ymm0
	xorl	%eax, %eax
	testq	%r10, %r10
	jz	.Lmm3_scalar
.Lmm3_vec:
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lmm3_vec
.Lmm3_scalar:
	cmpq	%rcx, %rax
	jae	.Lmm3_k_next
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	.Lmm3_scalar
.Lmm3_k_next:
	leaq	(%r15,%rcx,8), %r15
	incq	%rbp
	cmpq	%rsi, %rbp
	jb	.Lmm3_k

	leaq	(%r13,%rcx,8), %r13
	leaq	(%r14,%rsi,8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lmm3_i

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
