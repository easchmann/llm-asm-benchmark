	.text
	.globl spmv
	.p2align 4

spmv:
	push	rbp
	push	r15
	push	r14
	push	r13
	push	r12
	push	rb
	push	r10
	push	r11

	mov	rbp, rsp

	/* Args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [rsp+8]=y */
	/* After 8 pushes, [rsp+8] is at [rsp+72] */
	mov	r12, rdi				/* r12 = nrows */
	mov	r13, rdx				/* r13 = rowptr */
	mov	r14, rcx				/* r14 = col */
	mov	r15, r8				/* r15 = val */
	mov	rb, r9				/* rb = x */
	mov	r9, [rsp+72]			/* r9 = y */

	xor	rbx, rbx				/* rbx = i = 0 */

.row_loop:
	cmp	rbx, r12
	jge	.done

	/* r11 = rowptr[i], r10 = rowptr[i+1] */
	movsxd	r11, [r13 + rbx*8]
	movsxd	r10, [r13 + (rbx+1)*8]

	/* xmm0 = 0.0 (accumulator) */
	xorpd	xmm0, xmm0

	/* Inner loop: for k = r11; k < r10; k++ */
	cmp	r11, r10
	jge	.store_row

.inner_loop:
	/* rax = col[k] */
	movsxd	rax, [r14 + r11*8]

	/* Load val[k] into xmm1 */
	movsd	xmm1, [r15 + r11*8]

	/* Load x[col[k]] into xmm2 */
	movsd	xmm2, [rb + rax*8]

	/* xmm0 += xmm1 * xmm2 */
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1

	inc	r11
	cmp	r11, r10
	jl	.inner_loop

.store_row:
	/* y[i] = xmm0 */
	movsd	[r9 + rbx*8], xmm0

	inc	rbx
	jmp	.row_loop

.done:
	mov	rsp, rbp
	pop	r11
	pop	r10
	pop	rb
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret
