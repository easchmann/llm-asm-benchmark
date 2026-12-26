	.text
	.globl syrk
	.type syrk, @function
	.code 64

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	#
	# System V x86-64:
	#   %rdi = n
	#   %rsi = m
	#   %rdx = alpha (as low 64 bits, but actually double is in %xmm0)
	#   Wait, let me reconsider. For System V, the first 6 integer/pointer args go in
	#   %rdi, %rsi, %rdx, %rcx, %r8, %r9. But doubles are in SSE registers.
	#
	# Actually, the calling convention for this signature:
	#   void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	#
	# In System V AMD64 ABI:
	#   - Integer/pointer arguments: n -> %rdi, m -> %rsi, C -> %rdx? No wait.
	#   - Actually, the order of arguments in the call: n, m, alpha, beta, C, A
	#   - n (long) -> %rdi
	#   - m (long) -> %rsi
	#   - alpha (double) -> %xmm0
	#   - beta (double) -> %xmm1
	#   - C (double*) -> %rdx
	#   - A (const double*) -> %rcx
	#
	# Wait, that's not right either. The System V ABI says that floating point
	# arguments are placed in SSE registers, but they still count toward the
	# position for integer arguments. Let me think more carefully.
	#
	# Actually in the System V AMD64 ABI:
	# - Arguments are passed in order in the 6 argument registers.
	# - Integer arguments use RDI, RSI, RDX, RCX, R8, R9
	# - Floating point arguments use XMM0, XMM1, XMM2, XMM3, XMM4, XMM5
	# - But each argument, whether int or float, "consumes" a slot in the
	#   corresponding register type. So:
	#   arg0: n (long) -> %rdi
	#   arg1: m (long) -> %rsi
	#   arg2: alpha (double) -> %xmm0
	#   arg3: beta (double) -> %xmm1
	#   arg4: C (double*) -> %rdx
	#   arg5: A (const double*) -> %rcx
	#
	# Yes, that's correct.

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Save arguments
	mov	%rdi, %r14		# n
	mov	%rsi, %r13		# m
	mov	%rdx, %r12		# C pointer
	mov	%rcx, %rbx		# A pointer
	mov	%xmm0, %xmm6		# alpha
	mov	%xmm1, %xmm7		# beta

	# We'll iterate over i from 0 to n-1
	# For each i:
	#   First multiply lower triangle row i (columns 0..i) by beta
	#   Then for each k in 0..m-1, add alpha * A[i*m+k] * A[j*m+k] to C[i*n+j] for j=0..i

	mov	$0, %r11		# i = 0

.syrk_i_loop:
	cmp	%r14, %r11		# if i >= n, exit
	jge	.syrk_done

	# C row i starts at C + i*n
	# A row i starts at A + i*m

	# Compute pointers
	mov	%r14, %rax
	imul	%r11, %rax		# rax = i * n (number of doubles to offset for C)
	sal	%rax, 3		# multiply by 8 for bytes
	lea	(%r12, %rax), %rax		# %rax = &C[i][0]

	mov	%r13, %rcx
	imul	%r11, %rcx		# rcx = i * m
	sal	%rcx, 3		# multiply by 8
	lea	(%rbx, %rcx), %rcx		# %rcx = &A[i][0]

	# Step 1: Multiply C[i][0..i] by beta
	# j goes from 0 to i
	mov	$0, %r10		# j = 0

.syrk_beta_loop:
	cmp	%r11, %r10		# if j > i, exit
	jg	.syrk_beta_done

	# Load C[i*n + j], multiply by beta, store back
	mov	%r14, %rax
	imul	%r10, %rax		# rax = j * n
	sal	%rax, 3
	lea	(%r12, %rax), %rax		# &C[i][j] -- wait no, this is C[j][0] region

	# Actually C[i][j] is at C + i*n + j
	# Let me recompute: we need C[i][j] for j from 0 to i
	# C[i][j] = C + i*n + j

	mov	%r14, %rax
	imul	%r11, %rax		# rax = i * n
	add	%r10, %rax		# rax = i*n + j
	sal	%rax, 3
	lea	(%r12, %rax), %rax		# %rax = &C[i][j]

	movapd	%xmm7, %xmm0		# xmm0 = beta
	mulpd	%xmm0, (%rax)		# wait, mulpd with memory? 
	# Actually: mulpd src, dst -> dst = dst * src
	# So: mulpd %xmm0, %xmm1 would be xmm1 = xmm1 * xmm0
	# Let me load into xmm1, multiply by beta in xmm0, store

	movapd	(%rax), %xmm1		# xmm1 = C[i][j]
	mulpd	%xmm7, %xmm1		# xmm1 = C[i][j] * beta
	movapd	%xmm1, (%rax)		# store back

	inc	%r10
	jmp	.syrk_beta_loop

.syrk_beta_done:

	# Step 2: For k = 0 to m-1:
	#   val = A[i][k]
	#   For j = 0 to i:
	#     C[i][j] += alpha * val * A[j][k]

	mov	$0, %r10		# k = 0

.syrk_k_loop:
	cmp	%r13, %r10		# if k >= m, exit
	jge	.syrk_k_done

	# Load A[i][k] = A + i*m + k
	mov	%r13, %rax
	imul	%r11, %rax		# rax = i * m
	add	%r10, %rax		# rax = i*m + k
	sal	%rax, 3
	lea	(%rbx, %rax), %rax		# &A[i][k]
	movlpd	(%rax), %xmm0		# xmm0 = A[i][k] (lower double)

	# Compute alpha * A[i][k]
	mulpd	%xmm6, %xmm0		# xmm0 = alpha * A[i][k]

	# Now for j = 0 to i:
	#   C[i][j] += (alpha * A[i][k]) * A[j][k]
	mov	$0, %r9		# j = 0

.syrk_j_loop:
	cmp	%r11, %r9		# if j > i, exit
	jg	.syrk_j_done

	# Load A[j][k] = A + j*m + k
	mov	%r13, %rax
	imul	%r9, %rax		# rax = j * m
	add	%r10, %rax		# rax = j*m + k
	sal	%rax, 3
	lea	(%rbx, %rax), %rax		# &A[j][k]
	movlpd	(%rax), %xmm1		# xmm1 = A[j][k]

	# Compute (alpha * A[i][k]) * A[j][k]
	mulpd	%xmm0, %xmm1		# xmm1 = alpha * A[i][k] * A[j][k]

	# Load C[i][j] = C + i*n + j
	mov	%r14, %rax
	imul	%r11, %rax		# rax = i * n
	add	%r9, %rax		# rax = i*n + j
	sal	%rax, 3
	lea	(%r12, %rax), %rax		# &C[i][j]
	movlpd	(%rax), %xmm2		# xmm2 = C[i][j]

	# C[i][j] += product
	addpd	%xmm1, %xmm2		# xmm2 = C[i][j] + product
	movlpd	%xmm2, (%rax)		# store back

	inc	%r9
	jmp	.syrk_j_loop

.syrk_j_done:

	inc	%r10
	jmp	.syrk_k_loop

.syrk_k_done:

	# Increment i
	inc	%r11
	jmp	.syrk_i_loop

.syrk_done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
