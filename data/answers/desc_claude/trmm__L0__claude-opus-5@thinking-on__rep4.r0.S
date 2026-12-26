/* trmm: B := alpha * (unit lower triangular A)^T-style accumulation
 *
 *   for (i = 0; i < m; i++)
 *     for (j = 0; j < n; j++) {
 *       for (k = i+1; k < m; k++)
 *         B[i*n+j] += A[k*m+i] * B[k*n+j];
 *       B[i*n+j] *= alpha;
 *     }
 *
 * System V AMD64:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jle	.Ldone
	test	%rsi, %rsi
	jle	.Ldone

	mov	%rdi, %r13
	shl	$3, %r13		/* r13 = m*8  : A row stride in bytes */
	mov	%rsi, %r12
	shl	$3, %r12		/* r12 = n*8  : B row stride in bytes */

	vbroadcastsd %xmm0, %ymm15	/* ymm15 = alpha (broadcast) */

	xor	%r8, %r8		/* i = 0 */
	mov	%rcx, %r9		/* r9  = &B[i*n]  */
	lea	(%rdx,%r13), %r14	/* r14 = &A[(i+1)*m + i] */
	mov	%rdi, %r15
	dec	%r15			/* r15 = m-1-i = number of k steps */

	.p2align 4
.Li_loop:
	xor	%rbx, %rbx		/* j byte offset */
	mov	%r12, %rbp		/* remaining bytes in row = n*8 */

/* ---------------- 16 doubles per iteration ---------------- */
	.p2align 4
.Lj16:
	cmp	$128, %rbp
	jb	.Lj8
	lea	(%r9,%rbx), %rax
	vmovupd	(%rax), %ymm0
	vmovupd	32(%rax), %ymm1
	vmovupd	64(%rax), %ymm2
	vmovupd	96(%rax), %ymm3
	mov	%r15, %r10
	test	%r10, %r10
	jz	.Lk16_done
	mov	%r14, %r11
	add	%r12, %rax		/* -> row k = i+1 */
	.p2align 4
.Lk16:
	vbroadcastsd (%r11), %ymm4
	vmulpd	(%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rax), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	64(%rax), %ymm4, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	96(%rax), %ymm4, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	add	%r12, %rax
	add	%r13, %r11
	dec	%r10
	jnz	.Lk16
.Lk16_done:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	lea	(%r9,%rbx), %rax
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)
	vmovupd	%ymm2, 64(%rax)
	vmovupd	%ymm3, 96(%rax)
	add	$128, %rbx
	sub	$128, %rbp
	jmp	.Lj16

/* ---------------- 8 doubles ---------------- */
	.p2align 4
.Lj8:
	cmp	$64, %rbp
	jb	.Lj4
	lea	(%r9,%rbx), %rax
	vmovupd	(%rax), %ymm0
	vmovupd	32(%rax), %ymm1
	mov	%r15, %r10
	test	%r10, %r10
	jz	.Lk8_done
	mov	%r14, %r11
	add	%r12, %rax
	.p2align 4
.Lk8:
	vbroadcastsd (%r11), %ymm4
	vmulpd	(%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rax), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	add	%r12, %rax
	add	%r13, %r11
	dec	%r10
	jnz	.Lk8
.Lk8_done:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	lea	(%r9,%rbx), %rax
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)
	add	$64, %rbx
	sub	$64, %rbp
	jmp	.Lj8

/* ---------------- 4 doubles ---------------- */
	.p2align 4
.Lj4:
	cmp	$32, %rbp
	jb	.Lj1
	lea	(%r9,%rbx), %rax
	vmovupd	(%rax), %ymm0
	mov	%r15, %r10
	test	%r10, %r10
	jz	.Lk4_done
	mov	%r14, %r11
	add	%r12, %rax
	.p2align 4
.Lk4:
	vbroadcastsd (%r11), %ymm4
	vmulpd	(%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	add	%r12, %rax
	add	%r13, %r11
	dec	%r10
	jnz	.Lk4
.Lk4_done:
	vmulpd	%ymm15, %ymm0, %ymm0
	lea	(%r9,%rbx), %rax
	vmovupd	%ymm0, (%rax)
	add	$32, %rbx
	sub	$32, %rbp
	jmp	.Lj4

/* ---------------- scalar tail ---------------- */
	.p2align 4
.Lj1:
	test	%rbp, %rbp
	jz	.Lj_done
	lea	(%r9,%rbx), %rax
	vmovsd	(%rax), %xmm0
	mov	%r15, %r10
	test	%r10, %r10
	jz	.Lk1_done
	mov	%r14, %r11
	add	%r12, %rax
	.p2align 4
.Lk1:
	vmovsd	(%r11), %xmm4
	vmulsd	(%rax), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	add	%r12, %rax
	add	%r13, %r11
	dec	%r10
	jnz	.Lk1
.Lk1_done:
	vmulsd	%xmm15, %xmm0, %xmm0
	lea	(%r9,%rbx), %rax
	vmovsd	%xmm0, (%rax)
	add	$8, %rbx
	sub	$8, %rbp
	jmp	.Lj1

.Lj_done:
	add	%r12, %r9		/* next B row */
	add	%r13, %r14		/* A: (i+1)*m -> (i+2)*m */
	add	$8, %r14		/* A: column i -> column i+1 */
	dec	%r15
	inc	%r8
	cmp	%rdi, %r8
	jl	.Li_loop

	vzeroupper
.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
