	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	/* ymm0 = alpha broadcast to all four lanes (xmm0 low lane = alpha) */
	vunpcklpd	%xmm0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	/* r12 = n & -4 (number of j handled by 256-bit vectors) */
	movq	%rsi, %r12
	andq	$-4, %r12

	movq	%rcx, %r8		/* r8 = &B[i][0] */
	xorl	%r9d, %r9d		/* r9 = i = 0 */
.Li_loop:
	/* ---- accumulate: for k = i+1 .. m-1, B[i][:] += A[k][i] * B[k][:] ---- */
	leaq	1(%r9), %r11		/* r11 = k = i+1 */
	cmpq	%rdi, %r11
	jge	.Lscale			/* no k iterations: just scale the row */
	movq	%r9, %rax
	imulq	%rdi, %rax		/* i*m */
	addq	%rdi, %rax		/* i*m + m */
	addq	%r9, %rax		/* i*m + m + i = (i+1)*m + i */
	leaq	(%rdx,%rax,8), %rax	/* rax = &A[k][i], steps by 8*m per k */
	leaq	(%r8,%rsi,8), %r10	/* r10 = &B[k][0], steps by 8*n per k */
.Lk_loop:
	vbroadcastsd	(%rax), %ymm2	/* ymm2 = A[k][i] in all lanes */

	xorl	%ebx, %ebx		/* rbx = j = 0 */
.Lk_vec:
	cmpq	%r12, %rbx
	jge	.Lk_tail
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	(%r10,%rbx,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lk_vec
.Lk_tail:
	cmpq	%rsi, %rbx
	jge	.Lk_next
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	(%r10,%rbx,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lk_tail
.Lk_next:
	leaq	(%rax,%rdi,8), %rax	/* &A[k][i] -> &A[k+1][i] */
	leaq	(%r10,%rsi,8), %r10	/* &B[k][0] -> &B[k+1][0] */
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lk_loop

	/* ---- scale row i by alpha ---- */
.Lscale:
	xorl	%ebx, %ebx		/* j = 0 */
.Ls_vec:
	cmpq	%r12, %rbx
	jge	.Ls_tail
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_vec
.Ls_tail:
	cmpq	%rsi, %rbx
	jge	.Lrow_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Ls_tail
.Lrow_done:
	leaq	(%r8,%rsi,8), %r8	/* advance &B[i][0] to next row */
	incq	%r9
	cmpq	%rdi, %r9
	jl	.Li_loop

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
