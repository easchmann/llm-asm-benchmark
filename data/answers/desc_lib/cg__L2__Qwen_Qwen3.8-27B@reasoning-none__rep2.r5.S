	.text
	.globl cg
	.type cg, @function
	.code64

cg:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 32          # 128 bytes total frame, aligned
	mov	[rbp-8],  rdi    # nx
	mov	[rbp-16], rsi    # ny
	mov	[rbp-24], rdx    # nz
	mov	[rbp-32], rcx    # iters
	mov	[rbp-40], r8     # b
	mov	[rbp-48], r9     # x
	mov	[rbp-56], r10    # work

	mov	rax, [rbp-8]     # nx
	imul	rax, [rbp-16]   # * ny
	imul	rax, [rbp-24]   # * nz
	mov	r14, rax         # n = nx*ny*nz

	mov	rax, [rbp-16]    # ny
	imul	rax, [rbp-24]   # * nz
	mov	r15, rax         # i_stride = ny*nz

	mov	rax, [rbp-24]    # nz
	mov	r16, rax         # nz (for j_stride = nz)

	# work base
	mov	rax, [rbp-56]
	mov	r12, rax         # r_base = work
	leaq	r13, [rax + r14*8]   # p_base = work + n*8
	leaq	r11, [rax + r14*16]  # Ap_base = work + n*16

	# x pointer
	mov	rax, [rbp-48]
	mov	r10, rax         # x_ptr

	# b pointer
	mov	rax, [rbp-40]
	mov	r9, rax          # b_ptr

	# Compute Ap = A * x
	mov	r12, 0           # i loop counter
.Lax_i:
	mov	rax, r12
	cmp	rax, [rbp-8]
	jge	.Lax_iend
	mov	rcx, rax
	imul	rcx, r15       # i * i_stride
	mov	r13, 0           # j loop
.Lax_j:
	mov	rbx, r13
	cmp	rbx, [rbp-16]
	jge	.Lax_jend
	mov	r11, rax
	mov	r8, rbx
	imul	r8, r16        # j * nz
	add	r11, r8
	mov	r9, 0            # k loop
.Lax_k:
	mov	r10, r9
	cmp	r10, r16
	jge	.Lax_kend
	mov	r10, r11
	add	r10, r9         # linear index

	# load x[idx]
	mov	rax, r10
	shl	rax, 3
	mov	rax, [r10*8 + r10]  # this is wrong, let me fix
	# Actually: x_ptr + idx*8
	mov	rax, r10
	shl	rax, 3
	mov	rax, [rax + r10]
	movsd	xmm0, [rax]

	# 6 * x
	movsd	xmm1, xmm0
	addsd	xmm1, xmm0
	addsd	xmm0, xmm1
	addsd	xmm0, xmm1
	mulsd	xmm0, [cg_6]

	# subtract neighbors
	mov	rbx, r12
	test	rbx, rbx
	jz	.Lax_no_im
	mov	rax, r10
	sub	rax, r15
	shl	rax, 3
	movsd	xmm1, [rax + r10]
	subsd	xmm0, xmm1
.Lax_no_im:

	mov	rax, r12
	inc	rax
	cmp	rax, [rbp-8]
	jge	.Lax_no_ip
	mov	rax, r10
	add	rax, r15
	shl	rax, 3
	movsd	xmm1, [rax + r10]
	subsd	xmm0, xmm1
.Lax_no_ip:

	mov	rbx, r13
	test	rbx, rbx
	jz	.Lax_no_jm
	mov	rax, r10
	sub	rax, r16
	shl	rax, 3
	movsd	xmm1, [rax + r10]
	subsd	xmm0, xmm1
.Lax_no_jm:

	mov	rax, r13
	inc	rax
	cmp	rax, [rbp-16]
	jge	.Lax_no_jp
	mov	rax, r10
	add	rax, r16
	shl	rax, 3
	movsd	xmm1, [rax + r10]
	subsd	xmm0, xmm1
.Lax_no_jp:

	test	r9, r9
	jz	.Lax_no_km
	mov	rax, r10
	dec	rax
	shl	rax, 3
	movsd	xmm1, [rax + r10]
	subsd	xmm0, xmm1
.Lax_no_km:

	mov	rax, r9
	inc	rax
	cmp	rax, r16
	jge	.Lax_no_kp
	mov	rax, r10
	inc	rax
	shl	rax, 3
	movsd	xmm1, [rax + r10]
	subsd	xmm0, xmm1
.Lax_no_kp:

	# store to Ap
	mov	rax, r10
	shl	rax, 3
	movsd	[r11 + rax], xmm0

	inc	r9
	jmp	.Lax_k
.Lax_kend:
	inc	r13
	jmp	.Lax_j
.Lax_jend:
	inc	r12
	jmp	.Lax_i
.Lax_iend:

	# r = b - Ap
	mov	r12, 0
.Lr_init:
	mov	rax, r12
	cmp	rax, r14
	jge	.Lr_initend
	mov	rax, r12
	shl	rax, 3
	movsd	xmm0, [rax + r9]    # b
	movsd	xmm1, [rax + r11]   # Ap
	subsd	xmm0, xmm1
	movsd	[rax + r12], xmm0  # r
	inc	r12
	jmp	.Lr_init
.Lr_initend:

	# p = r
	mov	r12, 0
.Lp_init:
	mov	rax, r12
	cmp	rax, r14
	jge	.Lp_initend
	mov	rax, r12
	shl	rax, 3
	movsd	xmm0, [rax + r12]  # r
	movsd	[rax + r13], xmm0  # p
	inc	r12
	jmp	.Lp_init
.Lp_initend:

	# CG iterations
	mov	r12, [rbp-32]   # iters
	test	r12, r12
	jz	.Lcg_done

.Lcg_iter:
	# rTr = dot(r, r)
	movsd	xmm0, [cg_0]
	mov	r13, 0
.LrTr:
	mov	rax, r13
	cmp	rax, r14
	jge	.LrTr_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm1, [rax + r12]
	mulpd	xmm1, xmm1
	addpd	xmm0, xmm1
	inc	r13
	jmp	.LrTr
.LrTr_end:
	unpcklpd	xmm0, xmm0
	movhpd	xmm0, [cg_tmp]
	movsd	xmm0, [cg_tmp]
	movsd	[rbp-64], xmm0    # save rTr

	# Ap = A * p
	mov	r12, 0           # i loop
.Lapp_i:
	mov	rax, r12
	cmp	rax, [rbp-8]
	jge	.Lapp_iend
	mov	rcx, rax
	imul	rcx, r15       # i * i_stride
	mov	r13, 0           # j loop
.Lapp_j:
	mov	rbx, r13
	cmp	rbx, [rbp-16]
	jge	.Lapp_jend
	mov	r11, rax
	mov	r8, rbx
	imul	r8, r16        # j * nz
	add	r11, r8
	mov	r9, 0            # k loop
.Lapp_k:
	mov	r10, r9
	cmp	r10, r16
	jge	.Lapp_kend
	mov	r10, r11
	add	r10, r9         # linear index

	# load p[idx]
	mov	rax, r10
	shl	rax, 3
	movsd	xmm0, [rax + r13]

	# 6 * p
	movsd	xmm1, xmm0
	addsd	xmm1, xmm0
	addsd	xmm0, xmm1
	addsd	xmm0, xmm1
	mulsd	xmm0, [cg_6]

	# subtract neighbors
	mov	rbx, r12
	test	rbx, rbx
	jz	.Lapp_no_im
	mov	rax, r10
	sub	rax, r15
	shl	rax, 3
	movsd	xmm1, [rax + r13]
	subsd	xmm0, xmm1
.Lapp_no_im:

	mov	rax, r12
	inc	rax
	cmp	rax, [rbp-8]
	jge	.Lapp_no_ip
	mov	rax, r10
	add	rax, r15
	shl	rax, 3
	movsd	xmm1, [rax + r13]
	subsd	xmm0, xmm1
.Lapp_no_ip:

	mov	rbx, r13
	test	rbx, rbx
	jz	.Lapp_no_jm
	mov	rax, r10
	sub	rax, r16
	shl	rax, 3
	movsd	xmm1, [rax + r13]
	subsd	xmm0, xmm1
.Lapp_no_jm:

	mov	rax, r13
	inc	rax
	cmp	rax, [rbp-16]
	jge	.Lapp_no_jp
	mov	rax, r10
	add	rax, r16
	shl	rax, 3
	movsd	xmm1, [rax + r13]
	subsd	xmm0, xmm1
.Lapp_no_jp:

	test	r9, r9
	jz	.Lapp_no_km
	mov	rax, r10
	dec	rax
	shl	rax, 3
	movsd	xmm1, [rax + r13]
	subsd	xmm0, xmm1
.Lapp_no_km:

	mov	rax, r9
	inc	rax
	cmp	rax, r16
	jge	.Lapp_no_kp
	mov	rax, r10
	inc	rax
	shl	rax, 3
	movsd	xmm1, [rax + r13]
	subsd	xmm0, xmm1
.Lapp_no_kp:

	# store to Ap
	mov	rax, r10
	shl	rax, 3
	movsd	[r11 + rax], xmm0

	inc	r9
	jmp	.Lapp_k
.Lapp_kend:
	inc	r13
	jmp	.Lapp_j
.Lapp_jend:
	inc	r12
	jmp	.Lapp_i
.Lapp_iend:

	# pAp = dot(p, Ap)
	movsd	xmm0, [cg_0]
	mov	r13, 0
.LpAp:
	mov	rax, r13
	cmp	rax, r14
	jge	.LpAp_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm1, [rax + r13]   # p
	movsd	xmm2, [rax + r11]   # Ap
	mulpd	xmm1, xmm2
	addpd	xmm0, xmm1
	inc	r13
	jmp	.LpAp
.LpAp_end:
	unpcklpd	xmm0, xmm0
	movhpd	xmm0, [cg_tmp]
	movsd	xmm0, [cg_tmp]

	# alpha = rTr / pAp
	movsd	xmm1, [rbp-64]
	divsd	xmm1, xmm0
	movsd	xmm2, xmm1      # xmm2 = alpha

	# x = x + alpha*p
	mov	r13, 0
.Lx_upd:
	mov	rax, r13
	cmp	rax, r14
	jge	.Lx_upd_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm0, [rax + r10]  # x
	movsd	xmm1, [rax + r13]  # p
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	movsd	[rax + r10], xmm0  # x
	inc	r13
	jmp	.Lx_upd
.Lx_upd_end:

	# r = r - alpha*Ap
	mov	r13, 0
.Lr_upd:
	mov	rax, r13
	cmp	rax, r14
	jge	.Lr_upd_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm0, [rax + r12]  # r
	movsd	xmm1, [rax + r11]  # Ap
	mulsd	xmm1, xmm2
	subsd	xmm0, xmm1
	movsd	[rax + r12], xmm0  # r
	inc	r13
	jmp	.Lr_upd
.Lr_upd_end:

	# r_new_Tr = dot(r, r)
	movsd	xmm0, [cg_0]
	mov	r13, 0
.LrnTr:
	mov	rax, r13
	cmp	rax, r14
	jge	.LrnTr_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm1, [rax + r12]
	mulpd	xmm1, xmm1
	addpd	xmm0, xmm1
	inc	r13
	jmp	.LrnTr
.LrnTr_end:
	unpcklpd	xmm0, xmm0
	movhpd	xmm0, [cg_tmp]
	movsd	xmm0, [cg_tmp]

	# beta = r_new_Tr / rTr
	movsd	xmm1, xmm0
	divsd	xmm1, [rbp-64]
	movsd	xmm2, xmm1      # xmm2 = beta

	# p = r + beta*p
	mov	r13, 0
.Lp_upd:
	mov	rax, r13
	cmp	rax, r14
	jge	.Lp_upd_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm0, [rax + r12]  # r
	movsd	xmm1, [rax + r13]  # p
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	movsd	[rax + r13], xmm0  # p
	inc	r13
	jmp	.Lp_upd
.Lp_upd_end:

	dec	r12
	jnz	.Lcg_iter

.Lcg_done:
	# return dot(r, r)
	movsd	xmm0, [cg_0]
	mov	r13, 0
.Lfinal:
	mov	rax, r13
	cmp	rax, r14
	jge	.Lfinal_end
	mov	rax, r13
	shl	rax, 3
	movsd	xmm1, [rax + r12]
	mulpd	xmm1, xmm1
	addpd	xmm0, xmm1
	inc	r13
	jmp	.Lfinal
.Lfinal_end:
	unpcklpd	xmm0, xmm0
	movhpd	xmm0, [cg_tmp]
	movsd	xmm0, [cg_tmp]

	leave
	ret

	.section .rodata
	.align 8
cg_6:
	.double 6.0
cg_0:
	.double 0.0
cg_tmp:
	.space 8

	.section .note.GNU-stack,"",@progbits
	.size cg, .-cg
