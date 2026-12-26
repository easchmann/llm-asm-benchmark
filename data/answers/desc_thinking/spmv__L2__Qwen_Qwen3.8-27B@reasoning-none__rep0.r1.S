	.text
	.globl spmv
	.p2align 4

spmv:
	push	rbp
	push	r15
	push	r14
	push	r13
	push	r12
	push	rbx
	push	r10
	push	r11

	mov	rbp, rsp

	/* Args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [rsp+8]=y */
	/* After 8 pushes, [rsp+8] is at [rsp+72] */
	mov	r12, rdi			/* r12 = nrows */
	mov	r13, rdx			/* r13 = rowptr */
	mov	r14, rcx			/* r14 = col */
	mov	r15, r8			/* r15 = val */
	mov	rbx, r9			/* rbx = x */
	mov	r9, [rsp+72]		/* r9 = y */

	xor	r11, r11			/* r11 = i = 0 */

.row_loop:
	cmp	r11, r12
	jge	.done

	/* r10 = rowptr[i], rax = rowptr[i+1] */
	movsxd	r10, [r13 + r11*8]
	movsxd	rax, [r13 + (r11+1)*8]

	/* xmm0 = 0.0 (accumulator) */
	xorpd	xmm0, xmm0

	/* Inner loop: for k = r10; k < rax; k++ */
	cmp	r10, rax
	jge	.store_row

.inner_loop:
	/* rdx = col[k] */
	movsxd	rdx, [r14 + r10*8]

	/* Load val[k] into xmm1 */
	movsd	xmm1, [r15 + r10*8]

	/* Load x[col[k]] into xmm2 */
	movsd	xmm2, [rbx + rdx*8]

	/* xmm0 += xmm1 * xmm2 */
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1

	inc	r10
	cmp	r10, rax
	jl	.inner_loop

.store_row:
	/* y[i] = xmm0 */
	movsd	[r9 + r11*8], xmm0

	inc	r11
	jmp	.row_loop

.done:
	mov	rsp, rbp
	pop	r11
	pop	r10
	pop	rbx
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret
