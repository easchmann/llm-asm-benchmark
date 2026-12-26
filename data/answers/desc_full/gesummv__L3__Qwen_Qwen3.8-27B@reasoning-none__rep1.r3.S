	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	# Arguments (System V x86-64):
	# %rdi = n (long)
	# %xmm0 = alpha (double)
	# %xmm1 = beta (double)
	# %rsi = A (const double *)
	# %rdx = B (const double *)
	# %rcx = tmp (double *)
	# %r8  = x (const double *)
	# %r9  = y (double *)

	# Prologue: save callee-saved registers
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15

	mov    %rsp, %rbp

	# Save alpha and beta in callee-saved XMM registers
	movsd  %xmm0, %xmm14    # xmm14 = alpha
	movsd  %xmm1, %xmm15    # xmm15 = beta

	# Move pointers and n to callee-saved GPRs
	mov    %rdi, %r10       # r10 = n
	mov    %rsi, %r12       # r12 = A
	mov    %rdx, %r13       # r13 = B
	mov    %r8,  %r14       # r14 = x
	mov    %r9,  %r15       # r15 = y

	# Check if n <= 0
	test   %r10, %r10
	jle    .Lgesummv_done

	# Outer loop over rows i = 0 to n-1
	mov    $0, %rax         # rax = i

.Lgesummv_outer:
	cmp    %r10, %rax
	jge    .Lgesummv_done

	# Compute offset = i * n * 8
	mov    %r10, %rcx       # rcx = n
	imul   %rax, %rcx       # rcx = i * n
	shl    $3, %rcx         # rcx = i * n * 8 (bytes)

	lea    (%r12, %rcx), %rsi   # rsi = &A[i*n]
	lea    (%r13, %rcx), %rdx   # rdx = &B[i*n]

	# Compute dot product of row i of A with x
	# sum_a = sum_{j=0}^{n-1} A[i][j] * x[j]
	vpxor  %xmm0, %xmm0, %xmm0   # xmm0 = 0.0 (accumulator for sum_a)
	mov    $0, %r11              # r11 = j

.Lgesummv_dot_a:
	cmp    %r10, %r11
	jge    .Lgesummv_dot_b

	mov    %r11, %rax2
	shl    $3, %rax2

	movsd  (%rsi, %rax2), %xmm1  # xmm1 = A[i][j]
	movsd  (%r14, %rax2), %xmm2  # xmm2 = x[j]
	vmulsd %xmm2, %xmm1, %xmm1   # xmm1 = A[i][j] * x[j]
	vaddsd %xmm1, %xmm0, %xmm0   # sum_a += A[i][j] * x[j]

	inc    %r11
	jmp    .Lgesummv_dot_a

.Lgesummv_dot_b:
	# Compute dot product of row i of B with x
	# sum_b = sum_{j=0}^{n-1} B[i][j] * x[j]
	vpxor  %xmm1, %xmm1, %xmm1   # xmm1 = 0.0 (accumulator for sum_b)
	mov    $0, %r11              # r11 = j

.Lgesummv_dot_b_loop:
	cmp    %r10, %r11
	jge    .Lgesummv_compute

	mov    %r11, %rax2
	shl    $3, %rax2

	movsd  (%rdx, %rax2), %xmm2  # xmm2 = B[i][j]
	movsd  (%r14, %rax2), %xmm3  # xmm3 = x[j]
	vmulsd %xmm3, %xmm2, %xmm2   # xmm2 = B[i][j] * x[j]
	vaddsd %xmm2, %xmm1, %xmm1   # sum_b += B[i][j] * x[j]

	inc    %r11
	jmp    .Lgesummv_dot_b_loop

.Lgesummv_compute:
	# y[i] = alpha * sum_a + beta * sum_b
	# xmm0 = sum_a, xmm1 = sum_b, xmm14 = alpha, xmm15 = beta
	vmulsd %xmm14, %xmm0, %xmm2   # xmm2 = alpha * sum_a
	vmulsd %xmm15, %xmm1, %xmm3   # xmm3 = beta * sum_b
	vaddsd %xmm3, %xmm2, %xmm2    # xmm2 = result

	# Store to y[i]
	mov    %rax, %r11
	shl    $3, %r11
	movsd  %xmm2, (%r15, %r11)

	inc    %rax
	jmp    .Lgesummv_outer

.Lgesummv_done:
	leave
	ret

	.size gesummv, .-gesummv
