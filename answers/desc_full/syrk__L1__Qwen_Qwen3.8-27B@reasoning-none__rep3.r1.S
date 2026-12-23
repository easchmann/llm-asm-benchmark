	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Parameters:
	# rdi = n
	# rsi = m
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = C (double*)
	# rcx = A (const double*)
	#
	# We compute for i from 0 to n-1:
	#   for j from 0 to i:
	#     C[i*n+j] = beta * C[i*n+j] + alpha * dot(A[i][0..m-1], A[j][0..m-1])
	#
	# Only the lower triangle (j <= i) is updated.

	# Save callee-saved registers
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	mov    %rsp, %rbp

	# Save alpha and beta
	sub    $16, %rsp
	movsd  %xmm0, -8(%rbp)    # alpha
	movsd  %xmm1, -16(%rbp)   # beta

	# Load arguments into convenient registers
	mov    %rdi, %r12         # n
	mov    %rsi, %r13         # m
	mov    %rdx, %r14         # C
	mov    %rcx, %r15         # A

	# Load alpha and beta into XMM registers
	movsd  -8(%rbp), %xmm5    # alpha
	movsd  -16(%rbp), %xmm6   # beta

	# Outer loop: i = 0 to n-1
	mov    $0, %r8
.Louter_loop:
	cmp    %r12, %r8
	jge    .Ldone

	# Row i of A starts at A + i*m
	mov    %r15, %r9
	mov    %r8, %rax
	imul   %rax, %r13         # rax = i * m
	add    %r9, %rax          # rax = &A[i*m]
	mov    %rax, %rsi         # rsi = pointer to A[i][0]

	# For each j from 0 to i:
	mov    $0, %r10
.Linner_loop:
	cmp    %r8, %r10
	jg     .Lnext_i

	# Row j of A starts at A + j*m
	mov    %r15, %r11
	mov    %r10, %rax
	imul   %rax, %r13         # rax = j * m
	add    %r11, %rax          # rax = &A[j*m]
	mov    %rax, %rdi          # rdi = pointer to A[j][0]

	# Compute dot product: sum_k A[i][k] * A[j][k] for k=0..m-1
	# Use two accumulators for 2-way unrolling
	pxor   %xmm0, %xmm0        # accumulator 0
	pxor   %xmm1, %xmm1        # accumulator 1

	mov    %r13, %rcx          # rcx = m (count)

	# Handle 2 elements at a time
	shr    $1, %rcx            # rcx = m / 2
	test   %rcx, %rcx
	jz     .Ldot_remainder

.Ldot_loop_2:
	# Load two elements from row i
	movsd  (%rsi), %xmm2
	movsd  8(%rsi), %xmm3
	# Load two elements from row j
	movsd  (%rdi), %xmm4
	movsd  8(%rdi), %xmm5

	# Multiply and accumulate
	mulsd  %xmm2, %xmm4        # xmm4 = A[i][k] * A[j][k]
	addsd  %xmm4, %xmm0        # acc0 += ...

	mulsd  %xmm3, %xmm5        # xmm5 = A[i][k+1] * A[j][k+1]
	addsd  %xmm5, %xmm1        # acc1 += ...

	add    $16, %rsi
	add    $16, %rdi
	dec    %rcx
	jnz    .Ldot_loop_2

	# Combine accumulators
	addsd  %xmm1, %xmm0
	jmp    .Ldot_done

.Ldot_remainder:
	# Handle one remaining element if m is odd
	test   %r13, %r13
	jmp    .Ldot_done

.Ldot_done:
	# xmm0 now holds the dot product sum
	# C[i*n+j] = beta * C[i*n+j] + alpha * dot
	# C is at r14, element (i,j) is at r14 + (i*n + j) * 8

	mov    %r8, %rax
	imul   %rax, %r12         # rax = i * n
	add    %r10, %rax         # rax = i*n + j
	lea    (%r14, %rax, 8), %rax   # rax = &C[i*n+j]

	# Load current C[i][j]
	movsd  (%rax), %xmm2
	# Multiply by beta
	mulsd  %xmm6, %xmm2       # xmm2 = beta * C[i][j]
	# Multiply dot product by alpha
	mulsd  %xmm5, %xmm0       # xmm0 = alpha * dot
	# Add
	addsd  %xmm2, %xmm0       # xmm0 = result

	# Store result
	movsd  %xmm0, (%rax)

	# Next j
	inc    %r10
	jmp    .Linner_loop

.Lnext_i:
	# Next i
	inc    %r8
	jmp    .Louter_loop

.Ldone:
	add    $16, %rsp
	leave
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
