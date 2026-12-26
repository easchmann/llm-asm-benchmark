	.text
	.globl	cg
	.type	cg, @function

cg:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r10
	push	r11
	and	rsp, -32
	sub	rsp, 16
	mov	[rsp], r9			# x_ptr
	mov	[rsp+8], [rbp+8]		# work_ptr

	mov	r12, rdi			# nx
	mov	r13, rsi			# ny
	mov	r14, rdx			# nz
	mov	r15, rcx			# iters
	mov	rbx, r8			# b

	# ntotal = nx * ny * nz
	mov	rdx, r12
	imul	rdx, r13
	imul	rdx, r14
	mov	r11, rdx			# ntotal

	# ny_nz = ny * nz
	mov	rdx, r13
	imul	rdx, r14
	mov	r10, rdx			# ny_nz

	# Pointers
	mov	rax, [rsp+8]		# work_ptr
	mov	rcx, rax			# pA = work
	leaq	r8, [rax + r11*8]		# pR
	leaq	r9, [rax + r11*16]		# pP

	# A(x) -> pA
	mov	rax, [rsp]			# x_ptr
	push	r8
	push	r9
	push	r10
	push	r11
	mov	r8, rax				# u = x
	mov	r9, rcx				# v = pA
	mov	r10, 0
.cg_ax_i:
	cmp	r10, r11
	jge	.cg_ax_done
	mov	rax, r10
	mov	rcx, r14
	div	rcx
	mov	r11, rdx
	mov	rcx, r13
	div	rcx
	mov	r12, rdx
	mov	rcx, r13
	imul	rcx, r14
	movsd	xmm0, [r8 + r10*8]
	movsd	xmm1, xmm0
	addsd	xmm1, xmm0
	movsd	xmm2, xmm1
	addsd	xmm2, xmm1
	addsd	xmm2, xmm1
	cmp	rax, 0
	jle	.cg_ax_no_im
	mov	rax, r10
	sub	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_ax_no_im:
	mov	rcx, r12
	dec	r12
	cmp	rax, r12
	jge	.cg_ax_no_ip
	inc	r12
	mov	rax, r10
	add	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_ax_no_ip:
	test	r12, r12
	jz	.cg_ax_no_jm
	mov	rax, r10
	mov	rcx, r14
	sub	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_ax_no_jm:
	mov	rcx, r13
	dec	rcx
	cmp	r12, rcx
	jge	.cg_ax_no_jp
	mov	rax, r10
	mov	rcx, r14
	add	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_ax_no_jp:
	test	r11, r11
	jz	.cg_ax_no_km
	mov	rax, r10
	dec	rax
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_ax_no_km:
	mov	rcx, r14
	dec	rcx
	cmp	r11, rcx
	jge	.cg_ax_no_kp
	mov	rax, r10
	inc	rax
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_ax_no_kp:
	movsd	[r9 + r10*8], xmm2
	inc	r10
	jmp	.cg_ax_i
.cg_ax_done:
	pop	r11
	pop	r10
	pop	r9
	pop	r8

	# r = b - pA -> pR
	mov	r10, 0
.cg_r_loop:
	cmp	r10, r11
	jge	.cg_r_done
	movsd	xmm0, [rbx + r10*8]
	movsd	xmm1, [rcx + r10*8]
	subsd	xmm0, xmm1
	movsd	[r8 + r10*8], xmm0
	inc	r10
	jmp	.cg_r_loop
.cg_r_done:

	# p = r
	mov	r10, 0
.cg_cp_loop:
	cmp	r10, r11
	jge	.cg_cp_done
	movsd	xmm0, [r8 + r10*8]
	movsd	[r9 + r10*8], xmm0
	inc	r10
	jmp	.cg_cp_loop
.cg_cp_done:

	# rr = dot(r, r)
	pxor	xmm0, xmm0
	mov	r10, 0
.cg_rr_loop:
	cmp	r10, r11
	jge	.cg_rr_done
	movsd	xmm1, [r8 + r10*8]
	mulsd	xmm1, xmm1
	addsd	xmm0, xmm1
	inc	r10
	jmp	.cg_rr_loop
.cg_rr_done:
	movsd	[rsp-8], xmm0

	# Iteration
	mov	r10, 0
.cg_it_loop:
	cmp	r10, r15
	jge	.cg_it_done
	# A(p) -> pA
	push	r8
	push	r9
	push	r10
	push	r11
	mov	r8, r9
	mov	r9, rcx
	mov	r10, 0
.cg_it_a_i:
	cmp	r10, r11
	jge	.cg_it_a_done
	mov	rax, r10
	mov	rcx, r14
	div	rcx
	mov	r11, rdx
	mov	rcx, r13
	div	rcx
	mov	r12, rdx
	mov	rcx, r13
	imul	rcx, r14
	movsd	xmm0, [r8 + r10*8]
	movsd	xmm1, xmm0
	addsd	xmm1, xmm0
	movsd	xmm2, xmm1
	addsd	xmm2, xmm1
	addsd	xmm2, xmm1
	cmp	rax, 0
	jle	.cg_it_a_no_im
	mov	rax, r10
	sub	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_it_a_no_im:
	mov	rcx, r12
	dec	r12
	cmp	rax, r12
	jge	.cg_it_a_no_ip
	inc	r12
	mov	rax, r10
	add	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_it_a_no_ip:
	test	r12, r12
	jz	.cg_it_a_no_jm
	mov	rax, r10
	mov	rcx, r14
	sub	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_it_a_no_jm:
	mov	rcx, r13
	dec	rcx
	cmp	r12, rcx
	jge	.cg_it_a_no_jp
	mov	rax, r10
	mov	rcx, r14
	add	rax, rcx
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_it_a_no_jp:
	test	r11, r11
	jz	.cg_it_a_no_km
	mov	rax, r10
	dec	rax
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_it_a_no_km:
	mov	rcx, r14
	dec	rcx
	cmp	r11, rcx
	jge	.cg_it_a_no_kp
	mov	rax, r10
	inc	rax
	movsd	xmm3, [r8 + rax*8]
	subsd	xmm2, xmm3
.cg_it_a_no_kp:
	movsd	[r9 + r10*8], xmm2
	inc	r10
	jmp	.cg_it_a_i
.cg_it_a_done:
	pop	r11
	pop	r10
	pop	r9
	pop	r8

	# pq = dot(p, q)
	pxor	xmm0, xmm0
	mov	r10, 0
.cg_pq_loop:
	cmp	r10, r11
	jge	.cg_pq_done
	movsd	xmm1, [r9 + r10*8]
	movsd	xmm2, [rcx + r10*8]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	r10
	jmp	.cg_pq_loop
.cg_pq_done:

	# alpha = rr / pq
	movsd	xmm1, [rsp-8]
	divsd	xmm1, xmm0

	# x += alpha * p
	mov	r10, 0
.cg_xupd_loop:
	cmp	r10, r11
	jge	.cg_xupd_done
	movsd	xmm2, [rsp]
	add	rax, r10
	movsd	xmm2, [rsp + r10*8]
	movsd	xmm3, [r9 + r10*8]
	mulsd	xmm3, xmm1
	addsd	xmm2, xmm3
	movsd	[rsp + r10*8], xmm2
	inc	r10
	jmp	.cg_xupd_loop
.cg_xupd_done:

	# r -= alpha * q
	mov	r10, 0
.cg_rupd_loop:
	cmp	r10, r11
	jge	.cg_rupd_done
	movsd	xmm2, [r8 + r10*8]
	movsd	xmm3, [rcx + r10*8]
	mulsd	xmm3, xmm1
	subsd	xmm2, xmm3
	movsd	[r8 + r10*8], xmm2
	inc	r10
	jmp	.cg_rupd_loop
.cg_rupd_done:

	# rr_new = dot(r, r)
	pxor	xmm0, xmm0
	mov	r10, 0
.cg_rrn_loop:
	cmp	r10, r11
	jge	.cg_rrn_done
	movsd	xmm1, [r8 + r10*8]
	mulsd	xmm1, xmm1
	addsd	xmm0, xmm1
	inc	r10
	jmp	.cg_rrn_loop
.cg_rrn_done:

	# p = r + (rr_new/rr) * p
	movsd	xmm1, [rsp-8]
	movsd	xmm2, xmm0
	divsd	xmm2, xmm1
	mov	r10, 0
.cg_pupd_loop:
	cmp	r10, r11
	jge	.cg_pupd_done
	movsd	xmm3, [r8 + r10*8]
	movsd	xmm4, [r9 + r10*8]
	mulsd	xmm4, xmm2
	addsd	xmm3, xmm4
	movsd	[r9 + r10*8], xmm3
	inc	r10
	jmp	.cg_pupd_loop
.cg_pupd_done:

	# rr = rr_new
	movsd	[rsp-8], xmm0
	inc	r10
	jmp	.cg_it_loop
.cg_it_done:
	movsd	xmm0, [rsp-8]
	add	rsp, 16
	leave
	ret

	.size	cg, .-cg
