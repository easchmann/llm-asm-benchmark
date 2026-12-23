	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = alpha (double)
	# %rdx = beta  (double)
	# %rcx = A
	# %r8  = B
	# %r9  = tmp
	# (%rsp+8)  = x
	# (%rsp+16) = y

	# Save callee-saved registers
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r11

	# Set up frame pointer
	mov    %rsp, %rbp

	# Stack layout after 7 pushes (56 bytes):
	# Original (%rsp+8) = x is now at (%rsp + 56 + 8) = (%rsp + 64)
	# Original (%rsp+16) = y is now at (%rsp + 56 + 16) = (%rsp + 72)

	# Save alpha and beta on the stack
	mov    %rsi, 80(%rsp)     # save alpha bits
	mov    %rdx, 88(%rsp)     # save beta bits

	# Load arguments into registers
	mov    %rdi, %r12        # r12 = n
	mov    %rcx, %r13        # r13 = A
	mov    %r8,  %r14        # r14 = B
	mov    64(%rsp), %r11    # r11 = x
	mov    72(%rsp), %r15    # r15 = y

	# Check if n <= 0
	test   %r12, %r12
	jle    .Ldone

	mov    $0, %r10          # r10 = i

.Louter:
	cmp    %r12, %r10
	jge    .Ldone

	# Compute row offset = i * n * 8
	mov    %r10, %rax
	mov    %r12, %rcx
	mul    %rcx
	shl    $3, %rax
	lea    (%r13, %rax), %rcx   # rcx = &A[i*n]
	lea    (%r14, %rax), %rdx   # rdx = &B[i*n]

	# Dot product A row with x
	vpxor  %xmm0, %xmm0, %xmm0  # xmm0 = 0 (sum_a)
	mov    $0, %r9             # j = 0
.Ldot_a:
	cmp    %r12, %r9
	jge    .Ldot_b_start
	mov    %r9, %rax
	shl    $3, %rax
	movsd  (%rcx, %rax), %xmm1
	movsd  (%r11, %rax), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	inc    %r9
	jmp    .Ldot_a

.Ldot_b_start:
	vpxor  %xmm1, %xmm1, %xmm1  # xmm1 = 0 (sum_b)
	mov    $0, %r9
.Ldot_b:
	cmp    %r12, %r9
	jge    .Lcompute
	mov    %r9, %rax
	shl    $3, %rax
	movsd  (%rdx, %rax), %xmm2
	movsd  (%r11, %rax), %xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	inc    %r9
	jmp    .Ldot_b

.Lcompute:
	# y[i] = alpha * sum_a + beta * sum_b
	# Load alpha and beta from stack
	movsd  80(%rsp), %xmm2      # xmm2 = alpha
	vmulsd %xmm0, %xmm2, %xmm2  # xmm2 = alpha * sum_a
	movsd  88(%rsp), %xmm3      # xmm3 = beta
	vmulsd %xmm1, %xmm3, %xmm3  # xmm3 = beta * sum_b
	vaddsd %xmm3, %xmm2, %xmm2  # xmm2 = alpha*sum_a + beta*sum_b

	# Store to y[i]
	mov    %r10, %rax
	shl    $3, %rax
	movsd  %xmm2, (%r15, %rax)

	inc    %r10
	jmp    .Louter

.Ldone:
	leave
	ret

	.size gesummv, .-gesummv
