/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   q[i] = sum_j A[i*m+j] * p[j]        (A * p)
 *   s[j] = sum_i r[i] * A[i*m+j]        (A^T * r)
 *
 * A is n x m, row-major: A[i*m + j].
 * Uses only SSE2/AVX/AVX2 (no FMA3, no AVX-512). All loads/stores are
 * unaligned (vmovupd/vmovsd) since no array alignment is guaranteed.
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	mov	8(%rsp), %r11		/* r11 = r (7th arg, above return address) */

	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* Callee-saved steady-state map:
	 *   rbx = p     r12 = s     r13 = A
	 *   r14 = running row pointer of A
	 *   r15 = outer loop counter
	 * Scratch (no calls made, caller-saved regs are free):
	 *   rbp = m*8 (row stride in bytes)
	 *   r10 = vector byte limit = (m & ~3)*8 == (m*8) & ~31
	 *   rax = byte offset j within a row
	 *   r8  = running q pointer
	 *   r11 = running r pointer
	 */
	mov	%r9,  %rbx		/* p */
	mov	%rcx, %r12		/* s */
	mov	%rdx, %r13		/* A */

	mov	%rdi, %rbp
	shl	$3, %rbp		/* rbp = m*8, row stride in bytes */
	mov	%rbp, %r10
	and	$-32, %r10		/* r10 = (m & ~3)*8, vector byte limit */

/* ================================================================== */
/* Pass A: q[i] = dot(row_i, p)                                       */
/* ================================================================== */
	mov	%r13, %r14		/* row pointer starts at A */
	mov	%rsi, %r15		/* r15 = n */
.Lq_row:
	vxorpd	%xmm2, %xmm2, %xmm2	/* ymm2 = 0 (VEX-128 zeroes upper) */
	xor	%eax, %eax		/* j = 0 bytes */
.Lq_vec:
	cmp	%r10, %rax
	jae	.Lq_tail
	vmovupd	(%r14,%rax), %ymm0
	vmovupd	(%rbx,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0	/* ymm0 = A[j..j+3] * p[j..j+3] */
	vaddpd	%ymm0, %ymm2, %ymm2
	add	$32, %rax
	jmp	.Lq_vec
.Lq_tail:
	vxorpd	%xmm5, %xmm5, %xmm5	/* scalar tail accumulator (separate
					 * from ymm2: scalar AVX ops zero the
					 * rest of the register) */
.Lq_scal:
	cmp	%rbp, %rax
	jae	.Lq_done
	vmovsd	(%r14,%rax), %xmm0
	vmulsd	(%rbx,%rax), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	add	$8, %rax
	jmp	.Lq_scal
.Lq_done:
	/* Horizontal reduction of ymm2 (4 lanes) plus scalar tail sum. */
	vextractf128	$1, %ymm2, %xmm3	/* xmm3 = [l2, l3] */
	vaddpd	%xmm2, %xmm3, %xmm3		/* [l0+l2, l1+l3] */
	vunpckhpd %xmm3, %xmm3, %xmm4		/* xmm4 low = l1+l3 */
	vaddsd	%xmm4, %xmm3, %xmm3		/* 4-lane sum */
	vaddsd	%xmm5, %xmm3, %xmm3		/* + scalar tail */
	vmovsd	%xmm3, (%r8)			/* q[i] = result */
	add	$8, %r8
	add	%rbp, %r14			/* next row of A */
	dec	%r15
	jnz	.Lq_row

/* ================================================================== */
/* Pass B: s = A^T * r   as  s[j] = sum_i r[i]*A[i*m+j]                */
/* Phase 1 (i = 0): s[j] = r[0]*A[j]   (store; s was undefined).       */
/* Phase 2 (i = 1..n-1): s[j] += r[i]*A[row+j]   (accumulate).         */
/* ================================================================== */
	mov	%r13, %r14		/* reset row pointer to A */
	mov	%rsi, %r15		/* r15 = n */
	vbroadcastsd (%r11), %ymm4	/* ymm4 = r[0] */
	xor	%eax, %eax
.Ls1_vec:
	cmp	%r10, %rax
	jae	.Ls1_tail
	vmovupd	(%r14,%rax), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rax)
	add	$32, %rax
	jmp	.Ls1_vec
.Ls1_tail:
	vmovsd	(%r11), %xmm1		/* r[0] scalar */
.Ls1_scal:
	cmp	%rbp, %rax
	jae	.Ls1_end
	vmovsd	(%r14,%rax), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rax)
	add	$8, %rax
	jmp	.Ls1_scal
.Ls1_end:
	add	$8, %r11		/* advance r pointer */
	add	%rbp, %r14		/* advance row pointer */
	dec	%r15
	jz	.Ldone			/* n == 1: s complete, phase 2 empty */

.Ls2_row:
	vbroadcastsd (%r11), %ymm4	/* ymm4 = r[i] */
	xor	%eax, %eax
.Ls2_vec:
	cmp	%r10, %rax
	jae	.Ls2_tail
	vmovupd	(%r12,%rax), %ymm1	/* load s[j..j+3] (no overlap guaranteed) */
	vmovupd	(%r14,%rax), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rax)
	add	$32, %rax
	jmp	.Ls2_vec
.Ls2_tail:
.Ls2_scal:
	cmp	%rbp, %rax
	jae	.Ls2_end
	vmovsd	(%r12,%rax), %xmm0
	vmovsd	(%r14,%rax), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1	/* low 64 bits of ymm4 = r[i] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rax)
	add	$8, %rax
	jmp	.Ls2_scal
.Ls2_end:
	add	$8, %r11
	add	%rbp, %r14
	dec	%r15
	jnz	.Ls2_row

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
