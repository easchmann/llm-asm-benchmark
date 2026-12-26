	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r8
	pushq   %r9
	pushq   %r10
	pushq   %r11

	movq    %rdi, %r12      # n
	movq    %rsi, %r13      # L
	movq    %rdx, %r14      # x
	movq    %rcx, %r15      # y

	movq    $0, %rbx        # i = 0
.L_outer_loop:
	cmpq    %r12, %rbx
	jge     .L_outer_done

	# Compute row pointer: L + i * n * 8
	movq    %rbx, %rax
	imulq   %r12, %rax      # i * n
	shlq    $3, %rax        # * 8
	leaq    (%r13, %rax), %r8   # r8 = &L[i][0]

	# y pointer: y + i * 8
	movq    %rbx, %rax
	shlq    $3, %rax
	leaq    (%r15, %rax), %r9   # r9 = &y[i]

	# x pointer
	movq    %r14, %r10    # r10 = x
	# Length = i + 1
	leaq    1(%rbx), %r11   # r11 = i + 1

	# Zero accumulator for vectorized part
	vxorpd  %xmm0, %xmm0, %xmm0    # %xmm0 = 0

	# Vectorized inner loop: process 2 doubles at a time (128-bit)
.L_inner_vec:
	cmpq    $2, %r11
	jl      .L_inner_rem

	vmovupd 0(%r8), %xmm2
	vmovupd 0(%r10), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm3
	vaddpd  %xmm0, %xmm3, %xmm0

	addq    $16, %r8
	addq    $16, %r10
	subq    $2, %r11
	jmp     .L_inner_vec

.L_inner_rem:
	# Handle remaining 0 or 1 element with scalar operation
	testq   %r11, %r11
	jz      .L_reduce

	# Single element remainder
	movsd   0(%r8), %xmm2
	movsd   0(%r10), %xmm3
	vmulpd  %xmm2, %xmm3, %xmm2
	vaddsd  %xmm0, %xmm2, %xmm0

.L_reduce:
	# %xmm0 contains [sum0, sum1] where sum0 = sum of even-indexed products, sum1 = sum of odd-indexed products
	# Reduce to single scalar
	vshufpd $0x1, %xmm0, %xmm0, %xmm2   # %xmm2 = [sum1, sum0]
	vaddsd  %xmm0, %xmm2, %xmm0         # %xmm0 = sum0 + sum1

	# Store to y[i]
	vmovsd  %xmm0, 0(%r9)

	addq    $1, %rbx
	jmp     .L_outer_loop

.L_outer_done:
	popq    %r11
	popq    %r10
	popq    %r9
	popq    %r8
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size trmv, .-trmv
