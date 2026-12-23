	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	.cfi_startproc
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Incoming: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 40(%rsp) after pushes */
	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n (remaining rows) */
	movq	%rcx, %r14		/* r14 = s */
	movq	%r9, %r15		/* r15 = p */
	movq	40(%rsp), %rdi		/* rdi = current r pointer */

	movq	%r12, %rcx
	shlq	$3, %rcx		/* rcx = row stride in bytes = 8*m */

	movq	%r12, %r10
	shrq	$2, %r10
	shlq	$5, %r10		/* r10 = 32 * floor(m/4) bytes of full vectors */

	movq	%r12, %r11
	andq	$3, %r11		/* r11 = m % 4 scalar tail count */

	/* ---- zero s[0 .. m-1] ---- */
	vxorpd	%ymm6, %ymm6, %ymm6
	xorl	%r9d, %r9d		/* r9 = column byte offset */
.Lzs_vec_test:
	cmpq	%r10, %r9
	jge	.Lzs_vec_done
	vmovupd	%ymm6, (%r14,%r9)
	addq	$32, %r9
	jmp	.Lzs_vec_test
.Lzs_vec_done:
	movq	%r11, %rax
.Lzs_scalar_test:
	testq	%rax, %rax
	je	.Lzs_scalar_done
	vmovsd	%xmm6, (%r14,%r9)
	addq	$8, %r9
	decq	%rax
	jmp	.Lzs_scalar_test
.Lzs_scalar_done:

	/* ---- outer loop over n rows; rdx = current A row, rdi = &r[i], r8 = &q[i] ---- */
.Lrow:
	vbroadcastsd (%rdi), %ymm5	/* ymm5 = r[i] in all four lanes */
	vxorpd	%ymm0, %ymm0, %ymm0	/* ymm0 = q accumulator */
	xorl	%r9d, %r9d		/* column byte offset = 0 */

	/* fused vector loop: q dot product and s update */
.Lcol_vec_test:
	cmpq	%r10, %r9
	jge	.Lcol_vec_done
	vmovupd	(%rdx,%r9), %ymm1	/* A[i][j..j+3] */
	vmovupd	(%r15,%r9), %ymm2	/* p[j..j+3] */
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* q partial sums */
	vmovupd	(%r14,%r9), %ymm3	/* s[j..j+3] */
	vmulpd	%ymm5, %ymm1, %ymm4	/* r[i] * A[i][j..j+3] */
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r14,%r9)
	addq	$32, %r9
	jmp	.Lcol_vec_test
.Lcol_vec_done:

	/* horizontal reduction of ymm0 to one scalar in xmm0 low lane */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* scalar tail for the remaining m % 4 columns */
	movq	%r11, %rax
.Ltail_test:
	testq	%rax, %rax
	je	.Ltail_done
	vmovsd	(%rdx,%r9), %xmm1	/* A[i][j] */
	vmovsd	(%r15,%r9), %xmm2	/* p[j] */
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r14,%r9), %xmm3	/* s[j] */
	vmulsd	%xmm5, %xmm1, %xmm4	/* r[i] * A[i][j] */
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%r9)
	addq	$8, %r9
	decq	%rax
	jmp	.Ltail_test
.Ltail_done:

	vmovsd	%xmm0, (%r8)		/* q[i] = result */
	addq	%rcx, %rdx		/* advance A by one row (8*m bytes) */
	addq	$8, %rdi		/* advance r pointer */
	addq	$8, %r8			/* advance q pointer */
	decq	%r13
	jne	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.cfi_endproc
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
