	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* Load the seventh argument, r, from the stack. */
	movq	8(%rsp), %r10

	/* r11 is the number of columns handled by the four-wide loop. */
	movq	%rdi, %r11
	andq	$-4, %r11

	/* Clear s, whose initial contents are undefined. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lclear_vector:
	cmpq	%r11, %rax
	jae	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vector

.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lclear_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

.Lclear_done:
	testq	%rsi, %rsi
	jz	.Ldone

.Lrow_start:
	/* ymm2 accumulates q[i]; ymm3 contains r[i] in every lane. */
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd (%r10), %ymm3
	xorl	%eax, %eax

.Lrow_vector:
	cmpq	%r11, %rax
	jae	.Lreduce

	/* Load four elements of the current row. */
	vmovupd	(%rdx,%rax,8), %ymm4

	/* Accumulate four partial products for q[i]. */
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	/* Accumulate A[i][j] * r[i] into s[j]. */
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector

.Lreduce:
	/* Reduce the four q[i] partial sums to the low scalar of xmm2. */
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lrow_scalar:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	vmovsd	(%rdx,%rax,8), %xmm4

	/* q[i] += A[i][j] * p[j]. */
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	/* s[j] += A[i][j] * r[i]. */
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar

.Lrow_done:
	vmovsd	%xmm2, (%r8)

	/* Advance to the next matrix row and the next r/q elements. */
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jnz	.Lrow_start

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
