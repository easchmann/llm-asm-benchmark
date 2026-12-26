	.globl bicg
	.type bicg, @function

bicg:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# 6 pushes = 48 bytes; 7th arg (r) is at 56(%rsp)
	movq 56(%rsp), %r15   # r
	movq %rdi, %r14       # m
	movq %rsi, %r13       # n
	movq %rdx, %r12       # A
	# %rcx = s, %r8 = q, %r9 = p

	movq %r9, %r10        # r10 = p base (save for repeated use)

	# ================================================================
	# Part 1: q = A * p
	#   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# ================================================================

	testq %r13, %r13
	jz .q_done

	movq $0, %rbx          # row index i = 0
.q_outer:
	cmpq %r13, %rbx
	jge .q_done

	# rax = A + i*m*8
	movq %rbx, %rax
	imulq %r14, %rax
	salq $3, %rax
	addq %r12, %rax

	movq %r10, %r9         # r9 = p (reset to start of p each row)
	vpxor %ymm0, %ymm0, %ymm0
	movq %r14, %r11        # r11 = m (elements remaining in this row)

.q_inner:
	cmpq $4, %r11
	jl .q_tail

	vmovupd (%rax), %ymm1
	vmovupd (%r9), %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	addq $32, %rax
	addq $32, %r9
	subq $4, %r11
	jmp .q_inner

.q_tail:
	vpxor %xmm3, %xmm3, %xmm3
.q_tail_loop:
	testq %r11, %r11
	jz .q_reduce
	vmovsd (%r9), %xmm1
	vmulsd (%rax), %xmm1, %xmm1
	vaddsd %xmm1, %xmm3, %xmm3
	addq $8, %rax
	addq $8, %r9
	subq $1, %r11
	jmp .q_tail_loop

.q_reduce:
	# Horizontal sum of ymm0: [a,b,c,d] -> a+b+c+d
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [a+c, b+d]
	movhlps %xmm0, %xmm1          # xmm1[0] = b+d
	vaddsd %xmm1, %xmm0, %xmm0   # xmm0[0] = a+b+c+d
	vaddsd %xmm3, %xmm0, %xmm0   # add scalar tail

	vmovsd %xmm0, (%r8)
	addq $8, %r8
	addq $1, %rbx
	jmp .q_outer

.q_done:

	# ================================================================
	# Part 2: s = A^T * r
	#   s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	#   Process 4 columns at a time.
	# ================================================================

	testq %r14, %r14
	jz .s_done

	movq $0, %rbx          # column group start j = 0

.s_outer:
	# Only process a full group of 4 if at least 4 columns remain
	movq %r14, %rax
	subq %rbx, %rax
	cmpq $4, %rax
	jl .s_tail_cols

	vpxor %ymm0, %ymm0, %ymm0

	# r11 = A + j*8 (pointer to first element of this column group)
	leaq (%r12, %rbx, 8), %r11

	# r10 = pointer into r (current row)
	movq %r15, %r10

	# rax = stride = m*8
	movq %r14, %rax
	salq $3, %rax

	# rbp = n (row counter)
	movq %r13, %rbp

.s_inner:
	testq %rbp, %rbp
	jz .s_store_group
	vbroadcastsd (%r10), %ymm2
	vmovupd (%r11), %ymm1
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0

	addq %rax, %r11
	addq $8, %r10
	subq $1, %rbp
	jmp .s_inner

.s_store_group:
	vmovupd %ymm0, (%rcx)
	addq $32, %rcx
	addq $4, %rbx
	jmp .s_outer

.s_tail_cols:
	# Handle remaining 1-3 columns with scalar operations
	movq %r14, %rax
	salq $3, %rax          # rax = stride = m*8

.s_tail_col:
	cmpq %r14, %rbx
	jge .s_done

	vpxor %xmm0, %xmm0, %xmm0
	leaq (%r12, %rbx, 8), %r11   # r11 = A + col*8
	movq %r15, %r10               # r10 = r
	movq %r13, %rbp               # rbp = n (row counter)

.s_tail_row:
	testq %rbp, %rbp
	jz .s_tail_store
	vmovsd (%r11), %xmm1
	vmulsd (%r10), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	addq %rax, %r11
	addq $8, %r10
	subq $1, %rbp
	jmp .s_tail_row

.s_tail_store:
	vmovsd %xmm0, (%rcx)
	addq $8, %rcx
	addq $1, %rbx
	jmp .s_tail_col

.s_done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size bicg, .-bicg
