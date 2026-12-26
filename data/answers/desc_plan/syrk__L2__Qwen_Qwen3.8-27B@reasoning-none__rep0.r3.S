	.text
	.globl syrk
	.type syrk, @function

syrk:
	# Arguments (System V AMD64 ABI):
	# %rdi  = n
	# %rsi  = m
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdx  = C
	# %rcx  = A

	# Save callee-saved registers
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %rbp
	pushq  %r11

	# Preserve alpha and beta in callee-safe XMM registers
	movsd  %xmm0, %xmm6          # alpha
	movsd  %xmm1, %xmm7          # beta

	# Set up pointers and sizes
	movq   %rdi,  %r12           # r12 = n
	movq   %rsi,  %r13           # r13 = m
	movq   %rdx,  %rbp           # rbp = C
	movq   %rcx,  %r14           # r14 = A

	# Outer loop: i = 0 to n-1
	movq   $0, %rbx              # i = 0

.Louter:
	cmpq   %r12, %rbx
	je     .Lend

	# A[i] row pointer: A + i * m * 8
	movq   %rbx,  %r15
	imulq  %r13,  %r15
	shlq   $3,    %r15
	addq   %r14,  %r15           # r15 = A[i] row start

	# C[i] row pointer: C + i * n * 8
	movq   %rbx,  %r11
	imulq  %r12,  %r11
	shlq   $3,    %r11
	addq   %rbp,  %r11           # r11 = C[i] row start

	# Inner loop: j = 0 to i
	movq   $0, %r10             # j = 0

.Linner:
	cmpq   %rbx, %r10
	jg     .Linner_end

	# C[i][j] address: C[i] + j * 8
	movq   %r10,  %r9
	shlq   $3,    %r9
	addq   %r11,  %r9           # r9 = C[i][j] address

	# A[j] row pointer: A + j * m * 8
	movq   %r10,  %r8
	imulq  %r13,  %r8
	shlq   $3,    %r8
	addq   %r14,  %r8           # r8 = A[j] row start

	# Compute dot product of A[i] (r15) and A[j] (r8), length m (r13)
	pxor   %xmm0, %xmm0         # accumulator = 0.0

	# Setup k-loop pointers and counter
	movq   %r15,  %r10          # pointer to A[i][k] (reuse r10 as temp, j is saved elsewhere)
	movq   %r8,   %r13          # wait, r13 holds m. Let's re-think register usage.
	
	# Actually, let me re-allocate registers more carefully to avoid conflicts.
	# We need:
	#   r12 = n
	#   r13 = m
	#   rbp = C
	#   r14 = A
	#   rbx = i
	#   r11 = C[i] row start
	#   r15 = A[i] row start
	#   For inner loop:
	#     j needs a register. Let's use r10 for j.
	#     A[j] row start needs a register. Let's use r8 for A[j] row start.
	#     C[i][j] address needs a register. Let's use r9 for C[i][j].
	#   For k-loop:
	#     Need pointer to A[i][k] and A[j][k].
	#     A[i] row start is in r15. We can copy it to a temp.
	#     A[j] row start is in r8. We can use r8 directly or copy.
	#     Let's use r10 for the k-counter, but r10 is j.
	#     Let's use r13 for k-counter? No, r13 is m.
	#     Let's save m in a callee-saved register or use a different approach.
	#     
	# Revised plan:
	#   r12 = n
	#   r13 = m
	#   rbp = C
	#   r14 = A
	#   rbx = i
	#   r11 = C[i] row start
	#   r15 = A[i] row start
	#   r10 = j
	#   r8  = A[j] row start
	#   r9  = C[i][j] address
	#   For k-loop:
	#     We need two pointers and a counter.
	#     Let's use rax and rcx for the two pointers, and rdx for the counter.
	#     But rdx is used for C. Let's save C in rbp and use rdx for counter.
	#     Actually, rdx is an input register (C). We already moved it to rbp.
	#     So rdx is free.
	#     Let's use:
	#       rax = pointer to A[i][k]
	#       rcx = pointer to A[j][k]
	#       rdx = counter (m)
	#     But rcx is input register (A). We moved it to r14. So rcx is free.
	#     rax is free.
	#     So we can use rax, rcx, rdx for the k-loop.

	# Let's restart the register allocation for the k-loop part:
	#   rax = pointer to A[i][k]
	#   rcx = pointer to A[j][k]
	#   rdx = counter (m)

	# Recompute A[j] row start in r8
	movq   %r10,  %r8
	imulq  %r13,  %r8
	shlq   $3,    %r8
	addq   %r14,  %r8           # r8 = A[j] row start

	# Set up k-loop
	movq   %r15,  %rax           # rax = A[i] row start
	movq   %r8,   %rcx           # rcx = A[j] row start
	movq   %r13,  %rdx           # rdx = m

	pxor   %xmm0, %xmm0         # accumulator = 0.0

.Lkloop:
	cmpq   $0, %rdx
	je     .Lkdone

	testq  $1, %rdx
	jnz    .Lkloop_odd

	# Even: process 2 doubles
	movapd (%rax), %xmm1
	movapd (%rcx), %xmm2
	mulpd  %xmm2, %xmm1
	addpd  %xmm1, %xmm0

	addq   $16, %rax
	addq   $16, %rcx
	subq   $2,  %rdx
	jmp    .Lkloop

.Lkloop_odd:
	# Odd: process 1 double
	movsd  (%rax), %xmm1
	movsd  (%rcx), %xmm2
	mulsd  %xmm2, %xmm1
	addsd  %xmm1, %xmm0

	addq   $8,  %rax
	addq   $8,  %rcx
	subq   $1,  %rdx
	jmp    .Lkloop

.Lkdone:
	# Horizontal sum: sum the two lanes of xmm0
	movhpd %xmm0, %xmm1
	addsd  %xmm1, %xmm0         # xmm0 = dot product

	# Load C[i][j]
	movsd  (%r9), %xmm1         # C[i][j]

	# Compute: alpha * dot + beta * C[i][j]
	mulsd  %xmm6, %xmm0         # alpha * dot
	mulsd  %xmm7, %xmm1         # beta * C[i][j]
	addsd  %xmm1, %xmm0         # result

	# Store back to C[i][j]
	movsd  %xmm0, (%r9)

	# Next j
	addq   $1, %r10
	jmp    .Linner

.Linner_end:
	# Next i
	addq   $1, %rbx
	jmp    .Louter

.Lend:
	popq   %r11
	popq   %rbp
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret

	.size syrk, .-syrk
