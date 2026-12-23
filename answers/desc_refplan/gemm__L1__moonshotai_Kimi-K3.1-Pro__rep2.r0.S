	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx

	/* rbx = nj rounded down to a multiple of four. */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* Keep the scalar alpha and beta in xmm0 and xmm1. */
	vbroadcastsd	%xmm1, %ymm5

.Lrow_loop:
	/* Scale the current row of C by beta, four columns at a time. */
	xorl	%eax, %eax
.Lscale_vector:
	cmpq	%rbx, %rax
	jge	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vector

.Lscale_scalar:
	cmpq	%rsi, %rax
	jge	.Lstart_k
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar

.Lstart_k:
	xorl	%r11d, %r11d		/* k = 0 */
	movq	%r9, %r10		/* r10 = &B[0][0] */

.Lk_test:
	cmpq	%rdx, %r11
	jge	.Lrow_done

	/* xmm2/ymm2 = broadcast(alpha * A[i][k]). */
	vmulsd	(%r8,%r11,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		/* j = 0 */
.Lupdate_vector:
	cmpq	%rbx, %rax
	jge	.Lupdate_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vector

.Lupdate_scalar:
	cmpq	%rsi, %rax
	jge	.Lk_done
	vmulsd	(%r10,%rax,8), %xmm2, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lupdate_scalar

.Lk_done:
	incq	%r11
	leaq	(%r10,%rsi,8), %r10	/* advance to the next row of B */
	jmp	.Lk_test

.Lrow_done:
	leaq	(%rcx,%rsi,8), %rcx	/* advance to the next row of C */
	leaq	(%r8,%rdx,8), %r8	/* advance to the next row of A */
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
