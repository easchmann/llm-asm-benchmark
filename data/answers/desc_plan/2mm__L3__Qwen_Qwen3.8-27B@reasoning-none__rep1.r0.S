	.text
	.globl mm2
	.type mm2, @function

mm2:
	push %rbp
	mov %rsp, %rbp
	sub $64, %rsp	# Space for locals

	# Save arguments to local vars
	mov %rdi, -8(%rbp)	# ni
	mov %rsi, -16(%rbp)	# nj
	mov %rdx, -24(%rbp)	# nk
	mov %rcx, -32(%rbp)	# nl
	mov %r8, -40(%rbp)	# tmp
	mov %r9, -48(%rbp)	# A
	mov %r10, -56(%rbp)	# B
	mov %r11, -64(%rbp)	# C
	mov 8(%rbp), -72(%rbp)	# D

	movsd %xmm0, -80(%rbp)	# alpha
	movsd %xmm1, -88(%rbp)	# beta

	# Phase 1: tmp = alpha * (A * B)
	mov $0, %rax	# i
.L_p1_i:
	cmpl $0, -8(%rbp)	# Check ni
	jle .L_p1_done
	mov -8(%rbp), %rcx
	cmp %rax, %rcx
	jge .L_p1_done

	# i = rax
	# pA_row = A + i * nk * 8
	mov -48(%rbp), %rdx	# A
	mov -24(%rbp), %rcx	# nk
	imul %rax, %rcx
	shl $3, %rcx
	add %rdx, %rcx	# rcx = pA_row

	# pTmp_row = tmp + i * nj * 8
	mov -40(%rbp), %rdx	# tmp
	mov -16(%rbp), %rcx	# nj
	imul %rax, %rcx
	shl $3, %rcx
	add %rdx, %rcx	# rcx = pTmp_row

	# Zero init tmp row
	mov -16(%rbp), %rdx	# nj
	mov $0, %r8	# j
.L_p1_init:
	cmp %r8, %rdx
	jge .L_p1_k
	mov 0(%rcx), %xmm0
	vxorpd %xmm0, %xmm0
	movsd %xmm0, 0(%rcx)
	add $8, %rcx
	inc %r8
	jmp .L_p1_init

.L_p1_k:
	mov $0, %r8	# k
	mov -24(%rbp), %rdx	# nk
.L_p1_k_loop:
	cmp %r8, %rdx
	jge .L_p1_next_i

	# k = r8
	# Load A[i][k]
	mov -48(%rbp), %rdx	# A
	mov -24(%rbp), %rcx	# nk
	imul %rax, %rcx
	shl $3, %rcx
	mov %r8, %rax2
	shl $3, %rax2
	add %rcx, %rax2
	add %rdx, %rax2
	movsd 0(%rax2), %xmm0	# A[i][k]

	# scale = A[i][k] * alpha
	movsd -80(%rbp), %xmm1
	vmulsd %xmm1, %xmm0, %xmm0

	# j loop
	mov $0, %rax2	# j
	mov -16(%rbp), %rdx	# nj
.L_p1_j_loop:
	cmp %rax2, %rdx
	jge .L_p1_k_next

	# j = rax2
	# Load B[k][j]
	mov -56(%rbp), %rdx	# B
	mov -16(%rbp), %rcx	# nj
	imul %r8, %rcx	# k * nj
	shl $3, %rcx
	mov %rax2, %rax3
	shl $3, %rax3
	add %rcx, %rax3
	add %rdx, %rax3
	movsd 0(%rax3), %xmm1	# B[k][j]

	# tmp[i][j] += scale * B[k][j]
	mov -40(%rbp), %rdx	# tmp
	mov -16(%rbp), %rcx	# nj
	imul %rax, %rcx
	shl $3, %rcx
	mov %rax2, %rax4
	shl $3, %rax4
	add %rcx, %rax4
	add %rdx, %rax4
	movsd 0(%rax4), %xmm2
	vmulsd %xmm1, %xmm0, %xmm1
	vaddsd %xmm1, %xmm2, %xmm2
	movsd %xmm2, 0(%rax4)

	inc %rax2
	jmp .L_p1_j_loop

.L_p1_k_next:
	inc %r8
	jmp .L_p1_k_loop

.L_p1_next_i:
	inc %rax
	jmp .L_p1_i
.L_p1_done:

	# Phase 2: D = beta * D + (tmp * C)
	mov $0, %rax	# i
.L_p2_i:
	cmp %rax, %r12
	jge .L_p2_done

	# pD_row = D + i * nl * 8
	# pTmp_row = tmp + i * nj * 8
	# ... (similar logic)

	add %rbp, %rsp
	pop %rbp
	ret
	.size mm2, .-mm2
