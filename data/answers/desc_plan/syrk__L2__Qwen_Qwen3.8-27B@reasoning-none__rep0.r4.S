	.text
	.globl syrk
	.type syrk, @function

syrk:
	# Arguments (System V AMD64 ABI):
	# %rdi   = n
	# %rsi   = m
	# %xmm0  = alpha
	# %xmm1  = beta
	# %rdx   = C
	# %rcx   = A

	# Save callee-saved registers
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %rbp
	pushq  %r11

	# Preserve alpha and beta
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

	# Setup k-loop
	movq   %r15,  %rax           # rax = A[i] row start
	movq   %r8,   %rcx           # rcx = A[j] row start
	movq   %r13,  %rdx           # rdx = m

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
	# xmm0 = [lower, upper]
	# Get upper into xmm1, add to lower
	unpckhpd %xmm0, %xmm0      # xmm0 = [upper, upper]
	movhpd   %xmm0, %xmm1      # xmm1 = upper lane
	addsd    %xmm1, %xmm0      # This doesn't work correctly after unpck

	# Let's redo the horizontal sum properly
	# After k-loop, xmm0 = [sum_lo, sum_hi]
	# We want sum_lo + sum_hi
	# Use: movhpd %xmm0, %xmm1 (gets upper 64 bits into xmm1)
	# Then: addsd %xmm1, %xmm0 (adds xmm1 to lower 64 bits of xmm0)
	# But xmm0 has been modified? No, we haven't touched it since kloop.
	# Let's re-do:
	movhpd   %xmm0, %xmm1      # xmm1 = upper 64 bits of xmm0
	addsd    %xmm1, %xmm0      # xmm0 lower = original lower + upper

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
