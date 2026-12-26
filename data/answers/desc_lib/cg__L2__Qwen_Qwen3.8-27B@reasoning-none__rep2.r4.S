	.text
	.globl cg
	.type cg, @function
	.code64

cg:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 64

	mov	[rbp+8], rax       # save return address area (not needed, but keep stack aligned)
	# Actually just use the stack properly.
	# [rbp+8] = work
	mov	rax, [rbp+8]
	mov	[rbp-8], rax
	mov	[rbp-16], r8       # b
	mov	[rbp-24], r9       # x

	mov	r12, rdi           # nx
	mov	r13, rsi           # ny
	mov	r14, rdx           # nz
	mov	r15, rcx           # iters

	mov	rax, r12
	imul	rax, r13
	imul	rax, r14
	mov	rbp, rax           # rbp = n

	mov	rax, r13
	imul	rax, r14
	mov	rsi, rax           # rsi = i_stride = ny*nz

	mov	rax, [rbp-8]       # work
	mov	r8, rax            # r = work
	leaq	r9, [rax + rbp*8]
	leaq	r10, [rax + rbp*16]
	# r8 = r, r9 = p, r10 = Ap

	mov	rdx, [rbp-16]     # b
	mov	rax, [rbp-24]     # x

	# Compute Ap = A*x
	mov	rbx, 0
.Lax_i:
	cmp	rbx, r12
	jge	.Lax_iend
	mov	rax, rbx
	imul	rax, rsi
	mov	rcx, 0
.Lax_j:
	cmp	rcx, r13
	jge	.Lax_jend
	mov	r11, rax
	mov	rdx, rcx
	imul	rdx, r14
	add	r11, rdx
	mov	r9, 0
.Lax_k:
	cmp	r9, r14
	jge	.Lax_kend
	mov	rdx, r11
	add	rdx, r9

	mov	rax, rdx
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm0, [rax]

	movsd	xmm1, xmm0
	addsd	xmm1, xmm0
	addsd	xmm0, xmm1
	addsd	xmm0, xmm1
	mulsd	xmm0, [cg_6]

	test	rbx, rbx
	jz	.Lax_no_im
	mov	rax, rdx
	sub	rax, rsi
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lax_no_im:

	mov	rax, rbx
	inc	rax
	cmp	rax, r12
	jge	.Lax_no_ip
	mov	rax, rdx
	add	rax, rsi
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lax_no_ip:

	test	rcx, rcx
	jz	.Lax_no_jm
	mov	rax, rdx
	sub	rax, r14
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lax_no_jm:

	mov	rax, rcx
	inc	rax
	cmp	rax, r13
	jge	.Lax_no_jp
	mov	rax, rdx
	add	rax, r14
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lax_no_jp:

	test	r9, r9
	jz	.Lax_no_km
	mov	rax, rdx
	dec	rax
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lax_no_km:

	mov	rax, r9
	inc	rax
	cmp	rax, r14
	jge	.Lax_no_kp
	mov	rax, rdx
	inc	rax
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lax_no_kp:

	mov	rax, rdx
	shl	rax, 3
	add	rax, r10
	movsd	[rax], xmm0

.Lax_kend:
	inc	r9
	jmp	.Lax_k
.Lax_jend:
	inc	rcx
	jmp	.Lax_j
.Lax_iend:

	# r = b - Ap
	mov	r12, 0
.Lr_init:
	cmp	r12, rbp
	jge	.Lr_initend
	mov	rax, r12
	shl	rax, 3
	add	rax, rdx
	movsd	xmm0, [rax]
	mov	rax, r12
	shl	rax, 3
	add	rax, r10
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	[rax], xmm0
	inc	r12
	jmp	.Lr_init
.Lr_initend:

	# p = r
	mov	r12, 0
.Lp_init:
	cmp	r12, rbp
	jge	.Lp_initend
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	xmm0, [rax]
	mov	rax, r12
	shl	rax, 3
	add	rax, r9
	movsd	[rax], xmm0
	inc	r12
	jmp	.Lp_init
.Lp_initend:

	# CG iterations
	test	r15, r15
	jz	.Lcg_done

.Lcg_iter:
	# rTr = dot(r, r)
	movsd	xmm0, [cg_0]
	mov	r12, 0
.LrTr:
	cmp	r12, rbp
	jge	.LrTr_end
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	xmm1, [rax]
	mulpd	xmm1, xmm1
	addpd	xmm0, xmm1
	inc	r12
	jmp	.LrTr
.LrTr_end:
	unpcklpd	xmm0, xmm0
	movhpd	xmm0, [cg_tmp]
	movsd	xmm0, [cg_tmp]
	movsd	[rbp-32], xmm0

	# Ap = A*p
	mov	rbx, 0
.Lapp_i:
	cmp	rbx, r12
	jge	.Lapp_iend
	mov	rax, rbx
	imul	rax, rsi
	mov	rcx, 0
.Lapp_j:
	cmp	rcx, r13
	jge	.Lapp_jend
	mov	r11, rax
	mov	rdx, rcx
	imul	rdx, r14
	add	r11, rdx
	mov	r9, 0
.Lapp_k:
	cmp	r9, r14
	jge	.Lapp_kend
	mov	rdx, r11
	add	rdx, r9

	mov	rax, rdx
	shl	rax, 3
	add	rax, r9
	movsd	xmm0, [rax]

	movsd	xmm1, xmm0
	addsd	xmm1, xmm0
	addsd	xmm0, xmm1
	addsd	xmm0, xmm1
	mulsd	xmm0, [cg_6]

	test	rbx, rbx
	jz	.Lapp_no_im
	mov	rax, rdx
	sub	rax, rsi
	shl	rax, 3
	add	rax, r9
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lapp_no_im:

	mov	rax, rbx
	inc	rax
	cmp	rax, r12
	jge	.Lapp_no_ip
	mov	rax, rdx
	add	rax, rsi
	shl	rax, 3
	add	rax, r9
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lapp_no_ip:

	test	rcx, rcx
	jz	.Lapp_no_jm
	mov	rax, rdx
	sub	rax, r14
	shl	rax, 3
	add	rax, r9
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lapp_no_jm:

	mov	rax, rcx
	inc	rax
	cmp	rax, r13
	jge	.Lapp_no_jp
	mov	rax, rdx
	add	rax, r14
	shl	rax, 3
	add	rax, r9
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lapp_no_jp:

	test	r9, r9
	jz	.Lapp_no_km
	mov	rax, rdx
	dec	rax
	shl	rax, 3
	add	rax, r9
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lapp_no_km:

	mov	rax, r9
	inc	rax
	cmp	rax, r14
	jge	.Lapp_no_kp
	mov	rax, rdx
	inc	rax
	shl	rax, 3
	add	rax, r9
	movsd	xmm1, [rax]
	subsd	xmm0, xmm1
.Lapp_no_kp:

	mov	rax, rdx
	shl	rax, 3
	add	rax, r10
	movsd	[rax], xmm0

.Lapp_kend:
	inc	r9
	jmp	.Lapp_k
.Lapp_jend:
	inc	rcx
	jmp	.Lapp_j
.Lapp_iend:

	# pAp = dot(p, Ap)
	movsd	xmm1, [cg_0]
	mov	r12, 0
.LpAp:
	cmp	r12, rbp
	jge	.LpAp_end
	mov	rax, r12
	shl	rax, 3
	add	rax, r9
	movsd	xmm2, [rax]
	mov	rax, r12
	shl	rax, 3
	add	rax, r10
	movsd	xmm3, [rax]
	mulpd	xmm2, xmm3
	addpd	xmm1, xmm2
	inc	r12
	jmp	.LpAp
.LpAp_end:
	unpcklpd	xmm1, xmm1
	movhpd	xmm1, [cg_tmp]
	movsd	xmm1, [cg_tmp]

	# alpha = rTr / pAp
	movsd	xmm0, [rbp-32]
	divsd	xmm0, xmm1
	movsd	xmm1, xmm0      # xmm1 = alpha

	# x = x + alpha*p
	mov	r12, 0
.Lx_upd:
	cmp	r12, rbp
	jge	.Lx_upd_end
	mov	rax, r12
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	xmm0, [rax]
	mov	rax, r12
	shl	rax, 3
	add	rax, r9
	movsd	xmm2, [rax]
	mulsd	xmm2, xmm1
	addsd	xmm0, xmm2
	mov	rax, r12
	shl	rax, 3
	add	rax, [rbp-24]
	movsd	[rax], xmm0
	inc	r12
	jmp	.Lx_upd
.Lx_upd_end:

	# r = r - alpha*Ap
	mov	r12, 0
.Lr_upd:
	cmp	r12, rbp
	jge	.Lr_upd_end
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	xmm0, [rax]
	mov	rax, r12
	shl	rax, 3
	add	rax, r10
	movsd	xmm2, [rax]
	mulsd	xmm2, xmm1
	subsd	xmm0, xmm2
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	[rax], xmm0
	inc	r12
	jmp	.Lr_upd
.Lr_upd_end:

	# r_new_Tr = dot(r, r)
	movsd	xmm2, [cg_0]
	mov	r12, 0
.LrnTr:
	cmp	r12, rbp
	jge	.LrnTr_end
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	xmm3, [rax]
	mulpd	xmm3, xmm3
	addpd	xmm2, xmm3
	inc	r12
	jmp	.LrnTr
.LrnTr_end:
	unpcklpd	xmm2, xmm2
	movhpd	xmm2, [cg_tmp]
	movsd	xmm2, [cg_tmp]

	# beta = r_new_Tr / rTr
	movsd	xmm0, xmm2
	divsd	xmm0, [rbp-32]
	movsd	xmm1, xmm0      # xmm1 = beta

	# p = r + beta*p
	mov	r12, 0
.Lp_upd:
	cmp	r12, rbp
	jge	.Lp_upd_end
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	xmm0, [rax]
	mov	rax, r12
	shl	rax, 3
	add	rax, r9
	movsd	xmm2, [rax]
	mulsd	xmm2, xmm1
	addsd	xmm0, xmm2
	mov	rax, r12
	shl	rax, 3
	add	rax, r9
	movsd	[rax], xmm0
	inc	r12
	jmp	.Lp_upd
.Lp_upd_end:

	dec	r15
	jnz	.Lcg_iter

.Lcg_done:
	# return dot(r, r)
	movsd	xmm0, [cg_0]
	mov	r12, 0
.Lfinal:
	cmp	r12, rbp
	jge	.Lfinal_end
	mov	rax, r12
	shl	rax, 3
	add	rax, r8
	movsd	xmm1, [rax]
	mulpd	xmm1, xmm1
	addpd	xmm0, xmm1
	inc	r12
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
