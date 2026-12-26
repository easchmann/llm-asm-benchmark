	.globl syrk
	.type syrk, @function
	.file "syrk.s"

	.text

syrk:
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	sub    $40, %rsp

	# Save callee-saved XMM registers
	movapd %xmm6, (%rsp)
	movapd %xmm7, 16(%rsp)

	# Stash alpha and beta into callee-saved XMM registers
	movapd %xmm0, %xmm6       # xmm6 = alpha
	movapd %xmm1, %xmm7       # xmm7 = beta

	# Map parameters to callee-saved GPRs
	mov    %rdi, %r14         # r14 = n
	mov    %rsi, %r13         # r13 = m
	mov    %rcx, %rbp         # rbp = A base pointer
	# rdx = C base pointer (already in rdx)

	xor    %ebx, %ebx         # i = 0

.Li_loop:
	cmp    %rbx, %r14
	jge    .Ldone

	xor    %r12d, %r12d      # j = 0

.Lj_loop:
	cmp    %r12, %rbx
	jg     .Lnext_i

	# r15 = &A[i][0] = A + i*m*8
	mov    %rbx, %r15
	imul   %r13, %r15
	lea    (%rbp, %r15, 8), %r15

	# rax = &A[j][0] = A + j*m*8
	mov    %r12, %rax
	imul   %r13, %rax
	lea    (%rbp, %rax, 8), %rax

	# --- Dot product of A[i] and A[j] (m elements) ---
	xorps  %xmm2, %xmm2      # accumulator = [0.0, 0.0]

	mov    %r13, %rcx
	shr    $1, %rcx          # rcx = m / 2 (number of 2-wide groups)

.Ldot_pair:
	jz     .Ldot_tail
	movupd (%r15), %xmm0     # A[i][2k], A[i][2k+1]
	mulpd  (%rax), %xmm0     # element-wise multiply with A[j]
	addpd  %xmm0, %xmm2      # accumulate both lanes
	add    $16, %r15
	add    $16, %rax
	dec    %rcx
	jmp    .Ldot_pair

.Ldot_tail:
	# Handle the single remaining element if m is odd
	test   %r13b, $1
	jz     .Ldot_done
	movsd  (%r15), %xmm0
	mulsd  (%rax), %xmm0
	addsd  %xmm0, %xmm2

.Ldot_done:
	# Horizontal reduction: dot = xmm2[0] + xmm2[1]
	shufpd $1, %xmm2, %xmm0   # xmm0 = [xmm2[1], xmm2[1]]
	addsd  %xmm2, %xmm0       # xmm0[0] = xmm2[1] + xmm2[0] = dot

	# --- C[i][j] = beta * C[i][j] + alpha * dot ---
	# C[i][j] is at C + (i*n + j) * 8
	mov    %rbx, %rax
	imul   %r14, %rax         # rax = i * n
	add    %r12, %rax         # rax = i * n + j
	lea    (%rdx, %rax, 8), %rax

	movsd  (%rax), %xmm1     # xmm1 = C[i][j]
	mulsd  %xmm7, %xmm1      # xmm1 = beta * C[i][j]
	mulsd  %xmm6, %xmm0      # xmm0 = alpha * dot
	addsd  %xmm0, %xmm1      # xmm1 = beta*C[i][j] + alpha*dot
	movsd  %xmm1, (%rax)     # store back

	inc    %r12
	jmp    .Lj_loop

.Lnext_i:
	inc    %rbx
	jmp    .Li_loop

.Ldone:
	movapd (%rsp), %xmm6
	movapd 16(%rsp), %xmm7
	add    $40, %rsp
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	pop    %rbp
	ret

	.size syrk, .-syrk
