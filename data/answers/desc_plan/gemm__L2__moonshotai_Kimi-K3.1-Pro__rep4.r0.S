	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Broadcast alpha and beta.  Their low lanes remain available for
	   the 128-bit and scalar tails. */
	vbroadcastsd	%xmm0, %ymm2
	vbroadcastsd	%xmm1, %ymm3

	/* Row strides in bytes. */
	movq	%rsi, %r12
	shlq	$3, %r12		/* nj * 8: B and C row stride */
	movq	%rdx, %r13
	shlq	$3, %r13		/* nk * 8: A row stride */

	movq	%r8, %r14		/* Current A row */
	movq	%rcx, %r15		/* Current C row */
	xorl	%ebx, %ebx		/* i = 0 */

.Lrow_loop:
	cmpq	%rdi, %rbx
	jge	.Lfinish

	xorl	%ebp, %ebp		/* j = 0 */

.Lfour_check:
	leaq	4(%rbp), %rax
	cmpq	%rsi, %rax
	jg	.Lpair_check

	/* Accumulate four columns over k = 0 .. nk-1. */
	vxorpd	%ymm4, %ymm4, %ymm4
	movq	%r14, %r10
	leaq	(%r9,%rbp,8), %r11
	xorl	%eax, %eax		/* k = 0 */

.Lfour_k_loop:
	cmpq	%rdx, %rax
	jge	.Lfour_k_done

	vbroadcastsd	(%r10), %ymm7
	vmovupd	(%r11), %ymm6
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	addq	$8, %r10
	addq	%r12, %r11
	incq	%rax
	jmp	.Lfour_k_loop

.Lfour_k_done:
	vmovupd	(%r15,%rbp,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5	/* beta * original C */
	vmulpd	%ymm2, %ymm4, %ymm4	/* alpha * accumulated sum */
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%rbp,8)

	addq	$4, %rbp
	jmp	.Lfour_check

.Lpair_check:
	leaq	2(%rbp), %rax
	cmpq	%rsi, %rax
	jg	.Lscalar_check

	/* Accumulate the optional two-column tail. */
	vxorpd	%xmm4, %xmm4, %xmm4
	movq	%r14, %r10
	leaq	(%r9,%rbp,8), %r11
	xorl	%eax, %eax

.Lpair_k_loop:
	cmpq	%rdx, %rax
	jge	.Lpair_k_done

	vmovddup	(%r10), %xmm7
	vmovupd	(%r11), %xmm6
	vmulpd	%xmm7, %xmm6, %xmm6
	vaddpd	%xmm6, %xmm4, %xmm4

	addq	$8, %r10
	addq	%r12, %r11
	incq	%rax
	jmp	.Lpair_k_loop

.Lpair_k_done:
	vmovupd	(%r15,%rbp,8), %xmm5
	vmulpd	%xmm3, %xmm5, %xmm5
	vmulpd	%xmm2, %xmm4, %xmm4
	vaddpd	%xmm5, %xmm4, %xmm4
	vmovupd	%xmm4, (%r15,%rbp,8)

	addq	$2, %rbp

.Lscalar_check:
	cmpq	%rsi, %rbp
	jge	.Lrow_done

	/* Accumulate the optional final scalar column. */
	vxorpd	%xmm4, %xmm4, %xmm4
	movq	%r14, %r10
	leaq	(%r9,%rbp,8), %r11
	xorl	%eax, %eax

.Lscalar_k_loop:
	cmpq	%rdx, %rax
	jge	.Lscalar_k_done

	vmovsd	(%r10), %xmm7
	vmovsd	(%r11), %xmm6
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4

	addq	$8, %r10
	addq	%r12, %r11
	incq	%rax
	jmp	.Lscalar_k_loop

.Lscalar_k_done:
	vmovsd	(%r15,%rbp,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%rbp,8)

	incq	%rbp

.Lrow_done:
	addq	%r13, %r14
	addq	%r12, %r15
	incq	%rbx
	jmp	.Lrow_loop

.Lfinish:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
