	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* The seventh argument, r, is passed on the stack. */
	mov	8(%rsp), %r10

	/* r11 = m rounded down to a multiple of eight. */
	mov	%rdi, %r11
	and	$-8, %r11

	/* Initialize s[0:m] to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%eax, %eax
.Lzero_8:
	cmp	%r11, %rax
	jae	.Lzero_4
	vmovups	%ymm0, (%rcx,%rax,8)
	vmovups	%ymm0, 32(%rcx,%rax,8)
	add	$8, %rax
	jmp	.Lzero_8
.Lzero_4:
	test	$4, %edi
	jz	.Lzero_scalar
	vmovups	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
.Lzero_scalar:
	cmp	%rdi, %rax
	jae	.Lrows_entry
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lzero_scalar

.Lrows_entry:
	test	%rsi, %rsi
	jz	.Ldone

.Lrow_begin:
	/* Two vector accumulators for q[i]. */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vbroadcastsd	(%r10), %ymm6
	xor	%eax, %eax

	/* Process eight columns per iteration. */
.Lrow_vec_8:
	cmp	%r11, %rax
	jae	.Lrow_vec_4
	vmovupd	(%rdx,%rax,8), %ymm2
	vmovupd	32(%rdx,%rax,8), %ymm3

	vmulpd	(%r9,%rax,8), %ymm2, %ymm4
	vmulpd	32(%r9,%rax,8), %ymm3, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1

	vmulpd	%ymm6, %ymm2, %ymm4
	vmulpd	%ymm6, %ymm3, %ymm5
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm2
	vaddpd	32(%rcx,%rax,8), %ymm5, %ymm3
	vmovups	%ymm2, (%rcx,%rax,8)
	vmovups	%ymm3, 32(%rcx,%rax,8)

	add	$8, %rax
	jmp	.Lrow_vec_8

	/* A final four-column vector when (m mod 8) >= 4. */
.Lrow_vec_4:
	test	$4, %edi
	jz	.Lrow_reduce
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	(%r9,%rax,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmulpd	%ymm6, %ymm2, %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm2
	vmovups	%ymm2, (%rcx,%rax,8)
	add	$4, %rax

	/* Reduce the vector accumulators to one scalar in xmm0. */
.Lrow_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* Handle the remaining zero to three columns. */
.Lrow_scalar:
	cmp	%rdi, %rax
	jae	.Lrow_finish
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	(%r9,%rax,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm6, %xmm2, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lrow_scalar

.Lrow_finish:
	vmovsd	%xmm0, (%r8)

	/* Advance to the next row and its corresponding q/r elements. */
	lea	(%rdx,%rdi,8), %rdx
	add	$8, %r8
	add	$8, %r10
	dec	%rsi
	jne	.Lrow_begin

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
