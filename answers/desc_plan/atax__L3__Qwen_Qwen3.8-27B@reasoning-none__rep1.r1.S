	.text
	.globl atax
	.type atax, @function

atax:
	# Prologue
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Arguments (System V AMD64):
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	# Save arguments in callee-saved registers
	movq    %rdi, %r12      # r12 = m
	movq    %rsi, %r13      # r13 = n
	movq    %rdx, %r14      # r14 = A
	movq    %rcx, %r15      # r15 = x
	movq    %r9, %r10       # r10 = tmp (original)
	movq    %r8, %r11       # r11 = y

	# Step 1: tmp = A * x
	# For each row i (0..m-1), compute dot product of row i of A with x.
	# Store result in tmp[i].

	movq    $0, %rax        # i = 0
L_step1_outer:
	cmpq    %r12, %rax
	jge     L_step1_done

	# Initialize accumulator to zero
	vxorpd  %xmm0, %xmm0, %xmm0

	# Compute pointer to current row of A: A + i * n * 8
	movq    %r14, %rbx      # rbx = A base
	movq    %r13, %r8
	imulq   %rax, %r8       # r8 = n * i
	imulq   $8, %r8         # r8 = n * i * 8
	addq    %r8, %rbx       # rbx = pointer to A[i][0]

	movq    %r15, %rcx      # rcx = x pointer (start)

	# Remaining count = n
	movq    %r13, %rdx

	# Vectorized loop: process 4 doubles at a time
L_step1_vec:
	cmpq    $4, %rdx
	jl      L_step1_tail

	vmovupd 0(%rbx), %ymm1
	vmovupd 0(%rcx), %ymm2
	vmulpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm1, %ymm0, %ymm0

	addq    $32, %rbx
	addq    $32, %rcx
	subq    $4, %rdx
	jmp     L_step1_vec

	# Tail: process remaining 1-3 elements
L_step1_tail:
	je      L_step1_store

L_step1_scalar:
	vmovsd  0(%rbx), %xmm1
	vmovsd  0(%rcx), %xmm2
	vmulsd  %xmm2, %xmm1, %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0

	addq    $8, %rbx
	addq    $8, %rcx
	decq    %rdx
	jnz     L_step1_scalar

L_step1_store:
	# Store lower 64 bits of accumulator to tmp[i]
	vmovsd  %xmm0, (%r10)
	addq    $8, %r10        # advance tmp pointer

	incq    %rax
	jmp     L_step1_outer

L_step1_done:

	# Step 2: y = A^T * tmp
	# For each column j (0..n-1), compute sum over i of A[i][j] * tmp[i].
	# Store result in y[j].
	# A[i][j] is at offset i*n + j in A (0-based), so byte offset (i*n + j)*8.
	# For fixed j, as i increases, offset increases by n*8 bytes.

	movq    $0, %rax        # j = 0
L_step2_outer:
	cmpq    %r13, %rax
	jge     L_step2_done

	# Initialize accumulator to zero
	vxorpd  %xmm0, %xmm0, %xmm0

	# Pointer to A[0][j] = A + j * 8
	movq    %r14, %rbx
	movq    %rax, %r8
	salq    $3, %r8         # r8 = j * 8
	addq    %r8, %rbx       # rbx = A + j*8

	# Pointer to tmp[0]
	movq    %r10, %rcx      # rcx = tmp base (original)

	# Counter = m
	movq    %r12, %rdx

	# Stride for A in the i direction: n * 8 bytes
	movq    %r13, %r8
	salq    $3, %r8         # r8 = n * 8

	# Scalar inner loop over i (A access is strided, so scalar is simplest)
L_step2_scalar:
	cmpq    $0, %rdx
	je      L_step2_store

	vmovsd  0(%rbx), %xmm1
	vmovsd  0(%rcx), %xmm2
	vmulsd  %xmm2, %xmm1, %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0

	addq    %r8, %rbx       # rbx += n*8
	addq    $8, %rcx        # rcx += 8
	decq    %rdx
	jmp     L_step2_scalar

L_step2_store:
	# Store to y[j]
	vmovsd  %xmm0, (%r11)
	addq    $8, %r11        # advance y pointer

	incq    %rax
	jmp     L_step2_outer

L_step2_done:

	vzeroupper

	# Epilogue
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size atax, .-atax
