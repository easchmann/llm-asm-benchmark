	.text
	.globl mvt
	.type mvt, @function
mvt:
	# Arguments:
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	pushq %rbp
	movq %rsp, %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %r11
	pushq %r10
	pushq %rbx

	movq %rdi, %r12   # n
	movq %rsi, %r13   # x1
	movq %rdx, %r14   # x2
	movq %rcx, %r15   # y_1
	movq %r8, %rbx    # y_2
	movq %r9, %r10    # A

	cmpq $0, %r12
	je .Ldone

	# Part 1: for each row i: x1[i] += sum_j A[i][j] * y_1[j]
	movq $0, %r11      # i
.Lrow_outer:
	cmpq %r12, %r11
	je .Lpart1_done

	# base_A_row = A + i*n
	movq %r12, %rax
	imulq %r11, %rax
	addq %r10, %rax    # %rax = &A[i*n]

	# ptr_x1i = x1 + i*8
	movq %r11, %rcx
	salq $3, %rcx
	addq %r13, %rcx    # %rcx = &x1[i]

	movsd (%rcx), %xmm0

	movq $0, %r9       # j
.Lrow_inner:
	cmpq %r12, %r9
	je .Lrow_inner_done

	# A[i*n + j]
	movq %rax, %rdx
	movq %r9, %rcx
	salq $3, %rcx
	addq %rdx, %rcx
	movsd (%rcx), %xmm1

	# y_1[j]
	movq %r15, %rdx
	movq %r9, %rcx
	salq $3, %rcx
	addq %rdx, %rcx
	movsd (%rcx), %xmm2

	mulsd %xmm1, %xmm2
	addsd %xmm2, %xmm0

	incl %r9
	jmp .Lrow_inner

.Lrow_inner_done:
	movsd %xmm0, (%rcx)

	incl %r11
	jmp .Lrow_outer

.Lpart1_done:
	# Part 2: for each column i: x2[i] += sum_j A[j][i] * y_2[j]
	movq $0, %r11      # i
.Lcol_outer:
	cmpq %r12, %r11
	je .Lpart2_done

	# ptr_x2i = x2 + i*8
	movq %r11, %rcx
	salq $3, %rcx
	addq %r14, %rcx    # %rcx = &x2[i]

	movsd (%rcx), %xmm0

	movq $0, %r9       # j
.Lcol_inner:
	cmpq %r12, %r9
	je .Lcol_inner_done

	# A[j*n + i]
	movq %r12, %rax
	imulq %r9, %rax
	addq %r10, %rax    # &A[j*n]
	movq %r11, %rdx
	salq $3, %rdx
	addq %rax, %rdx    # %rdx = &A[j*n + i]
	movsd (%rdx), %xmm1

	# y_2[j]
	movq %rbx, %rax
	movq %r9, %rcx
	salq $3, %rcx
	addq %rax, %rcx
	movsd (%rcx), %xmm2

	mulsd %xmm1, %xmm2
	addsd %xmm2, %xmm0

	incl %r9
	jmp .Lcol_inner

.Lcol_inner_done:
	movsd %xmm0, (%rcx)

	incl %r11
	jmp .Lcol_outer

.Lpart2_done:
.Ldone:
	movq %rbp, %rsp
	popl %rbx
	popl %r10
	popl %r11
	popl %r12
	popl %r13
	popl %r14
	popl %r15
	popl %rbp
	ret

	.size mvt, .-mvt
