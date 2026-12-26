/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V calling convention:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Computes:
 *   for (j = 0; j < n; j++) y[j] = 0.0;
 *   for (i = 0; i < m; i++) {
 *     tmp[i] = sum_j A[i*n+j] * x[j];
 *     for (j = 0; j < n; j++) y[j] += A[i*n+j] * tmp[i];
 *   }
 *
 * Uses AVX (ymm) with scalar tails; no external calls.
 */

	.text
	.globl	atax
	.type	atax, @function
	.p2align 4
atax:
	push	%rbx
	push	%r12
	push	%r13

	mov	%rsi, %r13			# r13 = n

	/* r10 = n rounded down to a multiple of 4 */
	mov	%r13, %r10
	and	$-4, %r10

	/* ---------------- y[0..n-1] = 0.0 ---------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%eax, %eax			# j = 0
.Lzy4:
	cmp	%r10, %rax
	jae	.Lzy1
	vmovupd	%ymm0, (%r8,%rax,8)
	add	$4, %rax
	jmp	.Lzy4
.Lzy1:						# scalar tail
	cmp	%r13, %rax
	jae	.Lzy_done
	vmovsd	%xmm0, (%r8,%rax,8)
	inc	%rax
	jmp	.Lzy1
.Lzy_done:

	xor	%r12d, %r12d			# i = 0
	mov	%rdx, %rbx			# rbx = &A[i*n] (current row)

	.Lrow:
	/* -------- tmp[i] = dot(A_row, x) -------- */
	vxorpd	%ymm1, %ymm1, %ymm1		# 4-lane accumulator
	xor	%eax, %eax			# j = 0
.Ldot4:
	cmp	%r10, %rax
	jae	.Ldot_reduce
	vmovupd	(%rbx,%rax,8), %ymm2		# A[i*n+j .. j+3]
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2	# * x[j .. j+3]
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %rax
	jmp	.Ldot4
.Ldot_reduce:
	/* horizontal sum of ymm1 into xmm1[0] */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
.Ldot1:						# scalar tail
	cmp	%r13, %rax
	jae	.Ldot_done
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%rax
	jmp	.Ldot1
.Ldot_done:
	vmovsd	%xmm1, (%r9,%r12,8)		# tmp[i] = dot product

	/* -------- y[j] += A[i*n+j] * tmp[i] -------- */
	vbroadcastsd	(%r9,%r12,8), %ymm3	# ymm3 = tmp[i] (all lanes)
	xor	%eax, %eax			# j = 0
.Lyp4:
	cmp	%r10, %rax
	jae	.Lyp1
	vmovupd	(%r8,%rax,8), %ymm4		# y[j .. j+3]
	vmovupd	(%rbx,%rax,8), %ymm2		# A[i*n+j .. j+3]
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax,8)
	add	$4, %rax
	jmp	.Lyp4
.Lyp1:						# scalar tail
	cmp	%r13, %rax
	jae	.Lyp_done
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm3, %xmm2, %xmm2		# xmm3[0] = tmp[i]
	vaddsd	(%r8,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%rax,8)
	inc	%rax
	jmp	.Lyp1
.Lyp_done:

	lea	(%rbx,%r13,8), %rbx		# advance to next row of A
	inc	%r12
	cmp	%rdi, %r12
	jb	.Lrow

	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
