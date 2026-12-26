	.text
	.globl gesummv
	.type gesummv, @function
	.p2align 4

gesummv:
	# System V AMD64 ABI arguments:
	# rdi = n
	# rsi = alpha (double, in memory)
	# rdx = beta  (double, in memory)
	# rcx = A (ptr)
	# r8  = B (ptr)
	# r9  = tmp (ptr)
	# [rsp+8]  = x (ptr)
	# [rsp+16] = y (ptr)

	# Save callee-saved registers
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbx
	pushq   %r10
	pushq   %r11
	movq    %rsp, %rbp

	# Original stack frame:
	# [rsp+0]  = return address
	# [rsp+8]  = x
	# [rsp+16] = y
	# After 8 pushes (64 bytes), old rsp is at rbp.
	# So x is at [rbp+8], y is at [rbp+16]
	movq    8(%rbp),  %r12     # x
	movq    16(%rbp), %r13     # y

	movq    %rdi, %r14         # n
	movq    %rcx, %rbx         # A
	movq    %r8,  %r10         # B
	movq    %r9,  %r11         # tmp

	# Load alpha and beta
	movsd   (%rsi), %xmm4      # alpha
	movsd   (%rdx), %xmm5      # beta

	# Phase 1: tmp[i] = dot(A_row_i, x) for i = 0..n-1
	xorl    %r8d, %r8d         # i = 0
.Lp1_outer:
	cmpq    %r8, %r14
	jge     .Lp2_outer

	# Compute row base: A + i*n
	movq    %r14, %rax
	imulq   %r8, %rax          # rax = i * n
	leaq    (%rbx,%rax,8), %rcx  # rcx = A + i*n*8

	# Inner dot product loop
	xorl    %esi, %esi         # j = 0
	pxor    %xmm0, %xmm0       # accumulator for pairs
	pxor    %xmm1, %xmm1       # accumulator for odd element

	# Process n/2 pairs of doubles
	movq    %r14, %rdx
	shrq    $1, %rdx           # n/2
.Lp1_inner:
	testq   %rdx, %rdx
	jz      .Lp1_odd
	movapd  (%rcx,%rsi,8), %xmm2   # A[i*n + j], A[i*n + j+1]
	movapd  (%r12,%rsi,8), %xmm3   # x[j], x[j+1]
	mulpd   %xmm3, %xmm2
	addpd   %xmm2, %xmm0
	addq    $16, %rsi
	decq    %rdx
	jmp     .Lp1_inner
.Lp1_odd:
	# Handle odd element if n is odd
	movq    %r14, %rax
	andq    $1, %rax
	jz      .Lp1_combine
	movsd   (%rcx,%rsi,8), %xmm2
	movsd   (%r12,%rsi,8), %xmm3
	mulsd   %xmm3, %xmm2
	addsd   %xmm2, %xmm1
.Lp1_combine:
	# Combine xmm0[0] + xmm0[1] + xmm1[0]
	movapd  %xmm0, %xmm2
	shufpd  $0x1, %xmm0, %xmm0   # xmm0 = [xmm0[0], xmm0[0]]
	addsd   %xmm2, %xmm0         # xmm0[0] = xmm0[0] + xmm0[1]
	addsd   %xmm1, %xmm0         # add odd contribution
	# Store to tmp[i]
	movsd   %xmm0, (%r11,%r8,8)

	incq    %r8
	jmp     .Lp1_outer

.Lp2_outer:
	# Phase 2: y[i] = alpha * tmp[i] + beta * dot(B_row_i, x)
	xorl    %r8d, %r8d         # i = 0
.Lp2_outer_loop:
	cmpq    %r8, %r14
	jge     .Ldone

	# Compute row base: B + i*n
	movq    %r14, %rax
	imulq   %r8, %rax          # rax = i * n
	leaq    (%r10,%rax,8), %rcx  # rcx = B + i*n*8

	# Inner dot product loop
	xorl    %esi, %esi         # j = 0
	pxor    %xmm0, %xmm0       # accumulator for pairs
	pxor    %xmm1, %xmm1       # accumulator for odd element

	movq    %r14, %rdx
	shrq    $1, %rdx           # n/2
.Lp2_inner:
	testq   %rdx, %rdx
	jz      .Lp2_odd
	movapd  (%rcx,%rsi,8), %xmm2   # B[i*n + j], B[i*n + j+1]
	movapd  (%r12,%rsi,8), %xmm3   # x[j], x[j+1]
	mulpd   %xmm3, %xmm2
	addpd   %xmm2, %xmm0
	addq    $16, %rsi
	decq    %rdx
	jmp     .Lp2_inner
.Lp2_odd:
	movq    %r14, %rax
	andq    $1, %rax
	jz      .Lp2_combine
	movsd   (%rcx,%rsi,8), %xmm2
	movsd   (%r12,%rsi,8), %xmm3
	mulsd   %xmm3, %xmm2
	addsd   %xmm2, %xmm1
.Lp2_combine:
	movapd  %xmm0, %xmm2
	shufpd  $0x1, %xmm0, %xmm0   # xmm0 = [xmm0[0], xmm0[0]]
	addsd   %xmm2, %xmm0         # xmm0[0] = xmm0[0] + xmm0[1]
	addsd   %xmm1, %xmm0         # add odd contribution
	# xmm0 = dot(B_row_i, x)
	# Compute: y[i] = alpha * tmp[i] + beta * xmm0
	mulsd   %xmm5, %xmm0       # beta * (B*x)_i
	movsd   (%r11,%r8,8), %xmm2  # tmp[i]
	mulsd   %xmm4, %xmm2       # alpha * tmp[i]
	addsd   %xmm0, %xmm2       # alpha*tmp[i] + beta*(B*x)_i
	movsd   %xmm2, (%r13,%r8,8)  # y[i]

	incq    %r8
	jmp     .Lp2_outer_loop

.Ldone:
	# Restore callee-saved registers
	popq    %r11
	popq    %r10
	popq    %rbx
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	ret

	.size gesummv, .-gesummv
