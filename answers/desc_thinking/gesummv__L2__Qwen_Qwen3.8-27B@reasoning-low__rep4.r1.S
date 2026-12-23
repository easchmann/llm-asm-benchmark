	.globl gesummv
	.type gesummv, @function

gesummv:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# On entry: %rdi=n, %xmm0=alpha, %xmm1=beta, %rdx=A, %rcx=B, %r8=tmp, %r9=x
	# y is first stack arg: at rsp+48 (return addr) + 8 = rsp+56 after 6 pushes
	movq    56(%rsp), %r14    # r14 = y
	movq    %rdi, %r12        # r12 = n
	movsd   %xmm0, %xmm4      # xmm4 = alpha
	movsd   %xmm1, %xmm5      # xmm5 = beta
	# %rdx = A, %rcx = B, %r8 = tmp, %r9 = x

	# ---- Step 1: tmp = A * x ----
	xorq    %rbx, %rbx        # i = 0
	jmp     .row1_end
.row1:
	movq    %rbx, %rax
	imulq   %r12, %rax
	leaq    (%rdx, %rax, 8), %rax   # rax = &A[i*n]
	movq    %r9, %rsi         # rsi = x
	xorpd   %xmm0, %xmm0      # acc = 0
	movq    %r12, %r13
.dot1:
	movsd   (%rax), %xmm1
	mulsd   (%rsi), %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rax
	addq    $8, %rsi
	decq    %r13
	jnz     .dot1
	movsd   %xmm0, (%r8, %rbx, 8)   # tmp[i] = acc
	incq    %rbx
	cmpq    %r12, %rbx
.row1_end:
	jl      .row1

	# ---- Step 2: y = B * x ----
	xorq    %rbx, %rbx        # i = 0
	jmp     .row2_end
.row2:
	movq    %rbx, %rax
	imulq   %r12, %rax
	leaq    (%rcx, %rax, 8), %rax   # rax = &B[i*n]
	movq    %r9, %rsi         # rsi = x
	xorpd   %xmm0, %xmm0      # acc = 0
	movq    %r12, %r13
.dot2:
	movsd   (%rax), %xmm1
	mulsd   (%rsi), %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rax
	addq    $8, %rsi
	decq    %r13
	jnz     .dot2
	movsd   %xmm0, (%r14, %rbx, 8)  # y[i] = (B*x)[i]
	incq    %rbx
	cmpq    %r12, %rbx
.row2_end:
	jl      .row2

	# ---- Step 3: y[i] = alpha * tmp[i] + beta * y[i] ----
	xorq    %rbx, %rbx
	jmp     .scale_end
.scale:
	movsd   (%r8, %rbx, 8), %xmm0   # tmp[i]
	mulsd   %xmm4, %xmm0            # alpha * tmp[i]
	movsd   (%r14, %rbx, 8), %xmm1  # y[i] (currently Bx[i])
	mulsd   %xmm5, %xmm1            # beta * y[i]
	addsd   %xmm1, %xmm0
	movsd   %xmm0, (%r14, %rbx, 8)
	incq    %rbx
	cmpq    %r12, %rbx
.scale_end:
	jl      .scale

	# ---- Epilogue ----
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size gesummv, .-gesummv
