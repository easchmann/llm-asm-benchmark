	.globl gesummv
	.type gesummv, @function

gesummv:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Correct System V assignment:
	# %rdi = n, %xmm0 = alpha, %xmm1 = beta
	# %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y

	movq    %rdi, %r12        # r12 = n
	movsd   %xmm0, %xmm4      # xmm4 = alpha
	movsd   %xmm1, %xmm5      # xmm5 = beta

	# ---- Step 1: tmp = A * x ----
	xorq    %rbx, %rbx        # i = 0
	cmpq    %r12, %rbx
	jge     .step2
.row1:
	movq    %rbx, %rax
	imulq   %r12, %rax
	leaq    (%rsi, %rax, 8), %rax   # rax = &A[i*n]
	movq    %r8, %r13         # r13 = x pointer
	xorpd   %xmm0, %xmm0      # acc = 0
	movq    %r12, %r14
.dot1:
	movsd   (%rax), %xmm1
	mulsd   (%r13), %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rax
	addq    $8, %r13
	decq    %r14
	jnz     .dot1
	movsd   %xmm0, (%rcx, %rbx, 8)   # tmp[i] = acc
	incq    %rbx
	cmpq    %r12, %rbx
	jl      .row1

	# ---- Step 2: y = B * x ----
.step2:
	xorq    %rbx, %rbx        # i = 0
	cmpq    %r12, %rbx
	jge     .step3
.row2:
	movq    %rbx, %rax
	imulq   %r12, %rax
	leaq    (%rdx, %rax, 8), %rax   # rax = &B[i*n]
	movq    %r8, %r13         # r13 = x pointer
	xorpd   %xmm0, %xmm0      # acc = 0
	movq    %r12, %r14
.dot2:
	movsd   (%rax), %xmm1
	mulsd   (%r13), %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rax
	addq    $8, %r13
	decq    %r14
	jnz     .dot2
	movsd   %xmm0, (%r9, %rbx, 8)  # y[i] = (B*x)[i]
	incq    %rbx
	cmpq    %r12, %rbx
	jl      .row2

	# ---- Step 3: y[i] = alpha * tmp[i] + beta * y[i] ----
.step3:
	xorq    %rbx, %rbx
	cmpq    %r12, %rbx
	jge     .epilogue
.scale:
	movsd   (%rcx, %rbx, 8), %xmm0   # tmp[i]
	mulsd   %xmm4, %xmm0            # alpha * tmp[i]
	movsd   (%r9, %rbx, 8), %xmm1   # y[i] (currently Bx[i])
	mulsd   %xmm5, %xmm1            # beta * y[i]
	addsd   %xmm1, %xmm0
	movsd   %xmm0, (%r9, %rbx, 8)
	incq    %rbx
	cmpq    %r12, %rbx
	jl      .scale

	# ---- Epilogue ----
.epilogue:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size gesummv, .-gesummv
