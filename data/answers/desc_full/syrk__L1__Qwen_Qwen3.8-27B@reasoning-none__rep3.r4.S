	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Parameters (System V x86-64):
	# rdi = n
	# rsi = m
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = C (double*)
	# rcx = A (const double*)
	#
	# Compute: for i from 0 to n-1, for j from 0 to i:
	#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]

	# Save callee-saved registers
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15

	# Save alpha and beta on stack (16 bytes for two doubles)
	sub    $16, %rsp
	movsd  %xmm0, -8(%rsp)    # alpha
	movsd  %xmm1, -16(%rsp)   # beta

	# Load arguments into registers
	mov    %rdi, %r12         # r12 = n
	mov    %rsi, %r13         # r13 = m
	mov    %rdx, %r14         # r14 = C
	mov    %rcx, %r15         # r15 = A

	# Load alpha and beta into scratch XMM registers
	movsd  -8(%rsp), %xmm5    # xmm5 = alpha
	movsd  -16(%rsp), %xmm6   # xmm6 = beta

	# Outer loop: i = 0 to n-1
	mov    $0, %r8
.Louter_loop:
	cmp    %r12, %r8
	jge    .Ldone

	# Compute pointer to A[i]: A + i*m
	mov    %r15, %r9
	mov    %r8, %rax
	imul   %rax, %r13         # rax = i * m
	add    %r9, %rax          # rax = &A[i*m]
	mov    %rax, %rsi         # rsi = &A[i][0]

	# Inner loop: j = 0 to i
	mov    $0, %r10
.Linner_loop:
	cmp    %r8, %r10
	jg     .Lnext_i

	# Compute pointer to A[j]: A + j*m
	mov    %r15, %r11
	mov    %r10, %rax
	imul   %rax, %r13         # rax = j * m
	add    %r11, %rax         # rax = &A[j*m]
	mov    %rax, %rdi         # rdi = &A[j][0]

	# Compute dot product: sum_k A[i][k] * A[j][k] for k=0..m-1
	vxorpd %xmm0, %xmm0       # accumulator
	mov    %r13, %rcx         # rcx = m (number of elements)

	# 4-way unrolled dot product using SSE2
	# Handle 4 doubles at a time (32 bytes)
	mov    %rcx, %rax
	shr    $2, %rax           # rax = m / 4
	test   %rax, %rax
	jz     .Ldot_tail

.Ldot_loop_4:
	# Load 4 doubles from A[i]
	vmovupd 32(%rsi), %xmm2
	vmovupd (%rsi), %xmm3
	# Load 4 doubles from A[j]
	vmovupd 32(%rdi), %xmm4
	vmovupd (%rdi), %xmm5
	# Multiply and accumulate
	vmulpd %xmm2, %xmm4, %xmm4   # xmm4 = A[i][k+2..k+5] * A[j][k+2..k+5]
	vmulpd %xmm3, %xmm5, %xmm5   # xmm5 = A[i][k..k+3] * A[j][k..k+3]
	vaddpd %xmm5, %xmm0, %xmm0   # acc += ymm5
	vaddpd %xmm4, %xmm0, %xmm0   # acc += ymm4

	add    $32, %rsi
	add    $32, %rdi
	dec    %rax
	jnz    .Ldot_loop_4

.Ldot_tail:
	# Handle remaining elements (0-3)
	mov    %rcx, %rax
	and    $3, %rax           # rax = m % 4
	test   %rax, %rax
	jz     .Ldot_reduce

	# Handle up to 3 remaining elements one by one
.Ldot_tail_loop:
	dec    %rax
	jl     .Ldot_reduce
	vmovsd (%rsi), %xmm2
	vmovsd (%rdi), %xmm3
	vmulpd %xmm2, %xmm3, %xmm3
	vaddpd %xmm3, %xmm0, %xmm0
	add    $8, %rsi
	add    $8, %rdi
	jmp    .Ldot_tail_loop

.Ldot_reduce:
	# Sum the 2 doubles in xmm0 into a scalar
	# xmm0 = [s0, s1]
	vhaddpd %xmm0, %xmm0, %xmm0
	# Now xmm0 contains the dot product sum (in the lower double)

	# Compute C[i*n+j] address
	mov    %r8, %rax
	imul   %rax, %r12         # rax = i * n
	add    %r10, %rax         # rax = i*n + j
	lea    (%r14, %rax, 8), %rax   # rax = &C[i*n+j]

	# Load current C[i][j]
	vmovsd (%rax), %xmm2
	# Multiply by beta
	vmulsd %xmm6, %xmm2, %xmm2       # xmm2 = beta * C[i][j]
	# Multiply dot product by alpha
	vmulsd %xmm5, %xmm0, %xmm0       # xmm0 = alpha * dot
	# Add
	vaddsd %xmm2, %xmm0, %xmm0       # xmm0 = result

	# Store result
	vmovsd %xmm0, (%rax)

	# Next j
	inc    %r10
	jmp    .Linner_loop

.Lnext_i:
	inc    %r8
	jmp    .Louter_loop

.Ldone:
	add    $16, %rsp
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	pop    %rbp
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
