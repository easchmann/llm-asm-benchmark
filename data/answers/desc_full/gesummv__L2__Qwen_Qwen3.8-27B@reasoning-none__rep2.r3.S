	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# System V ABI x86-64:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# r8  = B
	# r9  = tmp
	# [rsp+8]  = x
	# [rsp+16] = y

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10

	# Save alpha and beta to stack (since they're in xmm registers which we need to preserve)
	# Also need x and y pointers from stack
	movq    %rdi, %r15              # r15 = n
	movq    %rdx, %r12              # r12 = A
	movq    %r8,  %rbx              # rbx = B
	movq    %r9,  %r13              # r13 = tmp
	movq    8(%rsp),  %r14          # r14 = x
	movq    16(%rsp), %r11          # r11 = y
	movsd   %xmm0, %xmm2            # xmm2 = alpha
	movsd   %xmm1, %xmm3            # xmm3 = beta

	# Check n == 0
	testq   %r15, %r15
	je      .Ldone

	# ============================================================
	# Phase 1: tmp = A * x
	# For i = 0 to n-1:
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	# ============================================================
	xorq    %r10, %r10              # r10 = i

.Lp1_loop:
	cmpq    %r15, %r10
	je      .Lp1_done

	# rax = &A[i*n] = A + i*n*8
	movq    %r10, %rax
	imulq   %r15, %rax              # rax = i * n
	imulq   $8, %rax                # rax = i * n * 8
	leaq    (%r12, %rax), %rax      # rax = &A[i*n]

	# Inner loop: dot product
	xorq    %rcx, %rcx              # rcx = j
	movapd  %xmm0, %xmm4            # xmm4 = 0.0 (accumulator)

.Lp1_inner:
	cmpq    %r15, %rcx
	je      .Lp1_inner_done

	movsd   (%rax, %rcx, 8), %xmm5  # xmm5 = A[i*n + j]
	movsd   (%r14, %rcx, 8), %xmm6  # xmm6 = x[j]
	mulsd   %xmm6, %xmm5            # xmm5 = A[i*n + j] * x[j]
	addsd   %xmm5, %xmm4            # xmm4 += A[i*n + j] * x[j]

	incq    %rcx
	jmp     .Lp1_inner

.Lp1_inner_done:
	movsd   %xmm4, (%r13, %r10, 8)  # tmp[i] = acc

	incq    %r10
	jmp     .Lp1_loop

.Lp1_done:
	# ============================================================
	# Phase 2: y = alpha * tmp
	# For i = 0 to n-1:
	#   y[i] = alpha * tmp[i]
	# ============================================================
	xorq    %r10, %r10              # r10 = i

.Lp2_loop:
	cmpq    %r15, %r10
	je      .Lp2_done

	movsd   (%r13, %r10, 8), %xmm4  # xmm4 = tmp[i]
	mulsd   %xmm2, %xmm4            # xmm4 = alpha * tmp[i]
	movsd   %xmm4, (%r11, %r10, 8)  # y[i] = alpha * tmp[i]

	incq    %r10
	jmp     .Lp2_loop

.Lp2_done:
	# ============================================================
	# Phase 3: y += beta * B * x
	# For i = 0 to n-1:
	#   dot = sum_{j=0}^{n-1} B[i*n + j] * x[j]
	#   y[i] += beta * dot
	# ============================================================
	xorq    %r10, %r10              # r10 = i

.Lp3_loop:
	cmpq    %r15, %r10
	je      .Lp3_done

	# rax = &B[i*n]
	movq    %r10, %rax
	imulq   %r15, %rax              # rax = i * n
	imulq   $8, %rax                # rax = i * n * 8
	leaq    (%rbx, %rax), %rax      # rax = &B[i*n]

	# Inner loop: dot product
	xorq    %rcx, %rcx              # rcx = j
	movapd  %xmm0, %xmm4            # xmm4 = 0.0 (accumulator)

.Lp3_inner:
	cmpq    %r15, %rcx
	je      .Lp3_inner_done

	movsd   (%rax, %rcx, 8), %xmm5  # xmm5 = B[i*n + j]
	movsd   (%r14, %rcx, 8), %xmm6  # xmm6 = x[j]
	mulsd   %xmm6, %xmm5            # xmm5 = B[i*n + j] * x[j]
	addsd   %xmm5, %xmm4            # xmm4 += B[i*n + j] * x[j]

	incq    %rcx
	jmp     .Lp3_inner

.Lp3_inner_done:
	# y[i] += beta * acc
	mulsd   %xmm3, %xmm4            # xmm4 = beta * acc
	movsd   (%r11, %r10, 8), %xmm5  # xmm5 = y[i]
	addsd   %xmm4, %xmm5            # xmm5 = y[i] + beta * acc
	movsd   %xmm5, (%r11, %r10, 8)  # y[i] = xmm5

	incq    %r10
	jmp     .Lp3_loop

.Lp3_done:
.Ldone:
	# Restore callee-saved registers
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
