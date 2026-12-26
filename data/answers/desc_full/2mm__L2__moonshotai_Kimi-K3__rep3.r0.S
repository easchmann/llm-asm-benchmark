/* mm2: D = alpha*A*B*C + beta*D
 *
 *   ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
 *   tmp=r8, A=r9, B/C/D on stack.
 *
 * Strategy:
 *   1. tmp = 0
 *   2. tmp(i,j) += (alpha*A(i,k)) * B(k,j)        (ikj, vectorized over j)
 *   3. D(i,:) = beta*D(i,:)
 *   4. D(i,l)  += tmp(i,j) * C(j,l)              (ikj, vectorized over l)
 * AVX (4 doubles/vector) with scalar tails for any size.
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* Save arguments in callee-saved / fixed registers */
	mov	%rdi, %r12		/* r12 = ni */
	mov	%rsi, %r13		/* r13 = nj */
	mov	%rdx, %r14		/* r14 = nk */
	mov	%rcx, %r15		/* r15 = nl */
	mov	%r8,  %rbx		/* rbx = tmp */
					/* r9  = A   */
	mov	48(%rsp), %r8		/* r8  = B (7th integer arg) */
	mov	56(%rsp), %r10		/* r10 = C */
	mov	64(%rsp), %r11		/* r11 = D */

	vbroadcastsd %xmm1, %ymm5	/* ymm5 = beta x4 */

	/* ---------------- 1. tmp = 0 ---------------- */
	mov	%r12, %rax
	imul	%r13, %rax		/* rax = ni*nj */
	mov	%rax, %rdx
	and	$-4, %rdx		/* rdx = vector part count */
	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%ecx, %ecx
.Lzvec:
	cmp	%rdx, %rcx
	jae	.Lzscal
	vmovupd	%ymm2, (%rbx,%rcx,8)
	add	$4, %rcx
	jmp	.Lzvec
.Lzscal:
	cmp	%rax, %rcx
	jae	.Lzdone
	vmovsd	%xmm2, (%rbx,%rcx,8)
	inc	%rcx
	jmp	.Lzscal
.Lzdone:

	/* ---------------- 2. tmp = alpha * A * B ---------------- */
	mov	%r13, %r10		/* (C pointer not needed yet) */
	and	$-4, %r10		/* r10 = nj & ~3 (vector bound) */
	xor	%esi, %esi		/* i = 0 */
.L1i:
	cmp	%r12, %rsi
	jae	.L1done

	mov	%rsi, %rdi
	imul	%r13, %rdi
	lea	(%rbx,%rdi,8), %rdi	/* rdi = &tmp[i][0] */
	mov	%rsi, %rdx
	imul	%r14, %rdx
	lea	(%r9,%rdx,8), %rdx	/* rdx = &A[i][0] */

	xor	%ecx, %ecx		/* k = 0 */
.L1k:
	cmp	%r14, %rcx
	jae	.L1kd

	vmulsd	(%rdx,%rcx,8), %xmm0, %xmm2	/* a = alpha * A[i][k] */
	vbroadcastsd %xmm2, %ymm2

	mov	%rcx, %rax
	imul	%r13, %rax
	lea	(%r8,%rax,8), %rax	/* rax = &B[k][0] */

	xor	%ebp, %ebp		/* j = 0 */
.L1jv:
	cmp	%r10, %rbp
	jae	.L1js
	vmovupd	(%rax,%rbp,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%rdi,%rbp,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi,%rbp,8)
	add	$4, %rbp
	jmp	.L1jv
.L1js:
	cmp	%r13, %rbp
	jae	.L1jd
	vmovsd	(%rax,%rbp,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rdi,%rbp,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi,%rbp,8)
	inc	%rbp
	jmp	.L1js
.L1jd:
	inc	%rcx
	jmp	.L1k
.L1kd:
	inc	%rsi
	jmp	.L1i
.L1done:

	/* ---------------- 3&4. D = tmp * C + beta * D ---------------- */
	mov	%r15, %r14		/* nk no longer needed */
	and	$-4, %r14		/* r14 = nl & ~3 (vector bound) */
	xor	%esi, %esi		/* i = 0 */
.L2i:
	cmp	%r12, %rsi
	jae	.L2done

	mov	%rsi, %rdi
	imul	%r15, %rdi
	lea	(%r11,%rdi,8), %rdi	/* rdi = &D[i][0] */
	mov	%rsi, %rdx
	imul	%r13, %rdx
	lea	(%rbx,%rdx,8), %rdx	/* rdx = &tmp[i][0] */

	/* scale row D[i][:] by beta */
	xor	%ebp, %ebp		/* l = 0 */
.L2sv:
	cmp	%r14, %rbp
	jae	.L2ss
	vmovupd	(%rdi,%rbp,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi,%rbp,8)
	add	$4, %rbp
	jmp	.L2sv
.L2ss:
	cmp	%r15, %rbp
	jae	.L2sd
	vmovsd	(%rdi,%rbp,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi,%rbp,8)
	inc	%rbp
	jmp	.L2ss
.L2sd:

	xor	%ecx, %ecx		/* j = 0 */
.L2j:
	cmp	%r13, %rcx
	jae	.L2jd

	vbroadcastsd (%rdx,%rcx,8), %ymm2	/* t = tmp[i][j] x4 */

	mov	%rcx, %rax
	imul	%r15, %rax
	lea	(%r10,%rax,8), %rax	/* rax = &C[j][0] */

	xor	%ebp, %ebp		/* l = 0 */
.L2lv:
	cmp	%r14, %rbp
	jae	.L2ls
	vmovupd	(%rax,%rbp,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%rdi,%rbp,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi,%rbp,8)
	add	$4, %rbp
	jmp	.L2lv
.L2ls:
	cmp	%r15, %rbp
	jae	.L2ld
	vmovsd	(%rax,%rbp,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rdi,%rbp,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi,%rbp,8)
	inc	%rbp
	jmp	.L2ls
.L2ld:
	inc	%rcx
	jmp	.L2j
.L2jd:
	inc	%rsi
	jmp	.L2i
.L2done:

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
