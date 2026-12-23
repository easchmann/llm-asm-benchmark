# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes: D = alpha * A*B*C + beta * D
#   tmp (ni x nj) is used to hold alpha*A*B as intermediate.
#
# Step 1: tmp(i,j) += alpha * A(i,k) * B(k,j)  for all i,k  (axpy along rows of B)
# Step 2: D(i,:) *= beta, then D(i,l) += tmp(i,j) * C(j,l)  (axpy along rows of C)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
#                 tmp=r8, A=r9, B=[rsp+8], C=[rsp+16], D=[rsp+24]

	.text
	.globl mm2
	.type mm2, @function
mm2:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $64, %rsp
	# locals: [rsp]=alpha, [rsp+8]=beta, [rsp+16]=ni, [rsp+24]=nj,
	#         [rsp+32]=nk, [rsp+40]=nl, [rsp+48]=C base, [rsp+56]=D base

	mov %rdi, 16(%rsp)		# ni
	mov %rsi, 24(%rsp)		# nj
	mov %rdx, 32(%rsp)		# nk
	mov %rcx, 40(%rsp)		# nl
	movsd %xmm0, (%rsp)		# alpha
	movsd %xmm1, 8(%rsp)		# beta
	mov 120(%rsp), %r13		# B base (running row pointer)
	mov 128(%rsp), %rax		# C
	mov %rax, 48(%rsp)
	mov %rax, %r14			# C running row pointer
	mov 136(%rsp), %rax		# D
	mov %rax, 56(%rsp)
	mov %rax, %r15			# D running row pointer
	mov %r8, %rbx			# tmp running row pointer
	mov %r8, %rbp			# tmp base
	mov %r9, %r12			# A running (element) pointer

	# ---------------- zero tmp (ni*nj doubles) ----------------
	mov 16(%rsp), %rax
	imul 24(%rsp), %rax		# count = ni*nj
	vxorpd %ymm2, %ymm2, %ymm2
.Lzero_vec:
	cmp $4, %rax
	jb .Lzero_tail
	vmovupd %ymm2, (%rbx)
	add $32, %rbx
	sub $4, %rax
	jmp .Lzero_vec
.Lzero_tail:
	test %rax, %rax
	je .Lzero_done
	movq $0, (%rbx)
	add $8, %rbx
	dec %rax
	jmp .Lzero_tail
.Lzero_done:

	# ---------------- tmp = alpha * A * B ----------------
	mov %rbp, %rbx			# tmp row i pointer
	mov 16(%rsp), %r10		# i counter (ni)
.Li1:
	mov 32(%rsp), %rdx		# k counter (nk)
.Lk:
	vmovsd (%r12), %xmm3		# A(i,k)
	vmulsd (%rsp), %xmm3, %xmm3	# * alpha
	vbroadcastsd %xmm3, %ymm3
	mov %r13, %r8			# B row k pointer
	mov %rbx, %r9			# tmp row i pointer
	mov 24(%rsp), %r11		# nj
	mov %r11, %rax
	shr $2, %rax
	je .Lk_tail
.Lk_vec:
	vmovupd (%r9), %ymm1
	vmovupd (%r8), %ymm2
	vmulpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd %ymm1, (%r9)
	add $32, %r9
	add $32, %r8
	dec %rax
	jne .Lk_vec
.Lk_tail:
	mov 24(%rsp), %r11
	and $3, %r11
	je .Lk_end
.Lk_scal:
	movsd (%r9), %xmm1
	movsd (%r8), %xmm2
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	movsd %xmm1, (%r9)
	add $8, %r9
	add $8, %r8
	dec %r11
	jne .Lk_scal
.Lk_end:
	mov 24(%rsp), %rax
	shl $3, %rax
	add %rax, %r13			# B -> next row
	add $8, %r12			# A -> next element in row i
	dec %rdx
	jne .Lk
	add %rax, %rbx			# tmp -> next row
	dec %r10
	jne .Li1

	# ---------------- D = tmp * C + beta * D ----------------
	mov %rbp, %rbx			# tmp row i pointer
	mov 40(%rsp), %r10		# i counter (ni)
	vbroadcastsd 8(%rsp), %ymm4	# beta broadcast
	movsd 8(%rsp), %xmm5		# beta scalar
.Li2:
	# scale current D row by beta
	mov %r15, %r9
	mov 40(%rsp), %r11		# nl
	mov %r11, %rax
	shr $2, %rax
	je .Lb_tail
.Lb_vec:
	vmovupd (%r9), %ymm1
	vmulpd %ymm4, %ymm1, %ymm1
	vmovupd %ymm1, (%r9)
	add $32, %r9
	dec %rax
	jne .Lb_vec
.Lb_tail:
	mov 40(%rsp), %r11
	and $3, %r11
	je .Lb_end
.Lb_scal:
	movsd (%r9), %xmm1
	vmulsd %xmm5, %xmm1, %xmm1
	movsd %xmm1, (%r9)
	add $8, %r9
	dec %r11
	jne .Lb_scal
.Lb_end:
	mov 24(%rsp), %r11		# j counter (nj)
.Lj:
	vmovsd (%rbx), %xmm3		# tmp(i,j)
	vbroadcastsd %xmm3, %ymm3
	mov %r14, %r8			# C row j pointer
	mov %r15, %r9			# D row i pointer
	mov 40(%rsp), %rax		# nl
	shr $2, %rax
	je .Lv_tail
.Lv_vec:
	vmovupd (%r9), %ymm1
	vmovupd (%r8), %ymm2
	vmulpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd %ymm1, (%r9)
	add $32, %r9
	add $32, %r8
	dec %rax
	jne .Lv_vec
.Lv_tail:
	mov 40(%rsp), %rdx
	and $3, %rdx
	je .Lv_end
.Lv_scal:
	movsd (%r9), %xmm1
	movsd (%r8), %xmm2
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	movsd %xmm1, (%r9)
	add $8, %r9
	add $8, %r8
	dec %rdx
	jne .Lv_scal
.Lv_end:
	mov 40(%rsp), %rax
	shl $3, %rax
	add %rax, %r14			# C -> next row (with j loop)
	add $8, %rbx			# tmp -> next element in row i
	dec %r11
	jne .Lj
	add %rax, %r15			# D -> next row
	mov 48(%rsp), %r14		# reset C row pointer to base
	dec %r10
	jne .Li2

	add $64, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
