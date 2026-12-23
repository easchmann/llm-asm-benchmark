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

	# Store alpha and beta on the stack since we'll overwrite rsi and rdq
	movsd  %xmm0, 0(%rsp)    # save alpha... wait, alpha is in rsi, not xmm0.
	# alpha is in %rsi (as a double bit pattern), beta in %rdx.
	# Let me save them on the stack.
	mov    %rsi, 8(%rsp)     # save alpha bits
	mov    %rdx, 16(%rsp)    # save beta bits

	mov    %rdi, %r12        # r12 = n
	mov    %rcx, %r13        # r13 = A
	mov    %r8,  %r14        # r14 = B
	# tmp in r9, we don't really need it for this computation
	mov    32(%rsp), %r15    # r15 = y  (original rsp+16, after pushing 6 regs = 48 bytes, so 16+48=64? No...)
	# Let me recompute: we pushed 6 registers = 48 bytes. So original (%rsp+8) is now (%rsp+48+8)=(%rsp+56), and original (%rsp+16) is now (%rsp+48+16)=(%rsp+64).
	# Wait, we also stored alpha and beta on the stack. Let me be careful.

	# After push x6, rsp points to a new frame. The original arguments on the stack are at higher addresses.
	# Original %rsp+8 = x, %rsp+16 = y.
	# After 6 pushes (48 bytes), the new %rsp is 48 bytes below original.
	# So x is at (%rsp + 48 + 8) = (%rsp + 56)
	#    y is at (%rsp + 48 + 16) = (%rsp + 64)

	mov    56(%rsp), %r11    # r11 = x
	mov    64(%rsp), %r15    # r15 = y

	test   %r12, %r12
	jle    .Ldone

	mov    $0, %r10          # r10 = i

.Louter:
	cmp    %r12, %r10
	jge    .Ldone

	# row offset = i * n * 8
	mov    %r10, %rax
	mov    %r12, %rcx
	mul    %rcx
	shl    $3, %rax
	lea    (%r13, %rax), %rcx   # rcx = &A[i*n]
	lea    (%r14, %rax), %rdx   # rdx = &B[i*n]

	# Dot product A row with x
	vpxor  %xmm0, %xmm0        # sum_a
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
	vpxor  %xmm1, %xmm1        # sum_b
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
	mov    8(%rsp), %rax
	movsd  %rax, %xmm2          # Hmm, need to load as double
	# Actually, I stored the bits in rax, but movsd expects a memory operand.
	# Let me load from the stack directly.
	movsd  8(%rsp), %xmm2       # xmm2 = alpha
	vmulsd %xmm0, %xmm2, %xmm2  # xmm2 = alpha * sum_a
	movsd  16(%rsp), %xmm3      # xmm3 = beta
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
