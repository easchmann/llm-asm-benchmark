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

	# Arguments:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	movq    %rdi, %r12      # r12 = m
	movq    %rsi, %r13      # r13 = n
	movq    %rdx, %r14      # r14 = A
	movq    %rcx, %r15      # r15 = x

	movq    %r8, %r10       # r10 = y
	movq    %r9, %r11       # r11 = tmp

	# Step 1: tmp = A * x
	# For each row i (0..m-1), compute dot product of A[i] with x.
	# Store in tmp[i].

	movq    $0, %rax        # i = 0
L_step1_outer:
	cmpq    %r12, %rax
	jge     L_step1_done

	# Accumulator for this row
	vxorpd  %ymm0, %ymm0

	# Pointers: A_row = A + i * n * 8, x_ptr = x
	movq    %r14, %rbx      # rbx = A_row pointer
	movq    %r13, %r8
	imulq   %rax, %r8
	imulq   $8, %r8
	addq    %r8, %rbx

	movq    %r15, %rcx      # rcx = x pointer

	# j counter
	movq    %r13, %rdx      # d = n (remaining)

	# Vectorized loop: 4 doubles at a time
L_step1_vec:
	cmpq    $4, %rdx
	jl      L_step1_tail

	vmovupd 0(%rbx), %ymm1
	vmovupd 0(%rcx), %ymm2
	vmulpd   %ymm2, %ymm1
	vaddpd   %ymm1, %ymm0

	addq    $32, %rbx
	addq    $32, %rcx
	subq    $4, %rdx
	jmp     L_step1_vec

L_step1_tail:
	je      L_step1_store

	# Scalar tail
L_step1_scalar:
	vmovsd  0(%rbx), %xmm1
	vmovsd  0(%rcx), %xmm2
	vmulsd  %xmm2, %xmm1
	vaddsd  %xmm1, %xmm0

	addq    $8, %rbx
	addq    $8, %rcx
	decq    %rdx
	jnz     L_step1_scalar

L_step1_store:
	# Store accumulator (lower 64 bits) to tmp[i]
	vmovsd  %xmm0, (%r11)

	addq    $8, %r11        # tmp pointer advances
	incq    %rax
	jmp     L_step1_outer

L_step1_done:

	# Step 2: y = A^T * tmp
	# For each column j (0..n-1), compute sum over i of A[i][j] * tmp[i].
	# Store in y[j].
	# A[i][j] is at A + i*n + j. So for fixed j, stride is n*8.

	movq    $0, %rax        # j = 0
L_step2_outer:
	cmpq    %r13, %rax
	jge     L_step2_done

	# Accumulator
	vxorpd  %ymm0, %ymm0

	# Pointer to A[0][j] = A + j*8
	movq    %r14, %rbx
	movq    %rax, %r8
	salq    $3, %r8
	addq    %r8, %rbx

	# Pointer to tmp
	movq    %r11, %rcx      # rcx = tmp pointer (reset to start of tmp)

	# But we need to reset tmp pointer to the beginning.
	# We saved tmp in r11 but r11 was advanced. Let's use the original.
	# Actually r11 was modified in step1. We need the original tmp pointer.
	# We don't have it anymore. Let's save it earlier or re-derive.
	# We can store the original tmp pointer somewhere. Let's use the fact that
	# we can compute it. Actually, let's just save it in a register at the start.
	# Let me restructure: save original pointers.

	# For now, let's assume we need to fix this. Let's save r9 (original tmp) in a callee-saved reg.
	# Actually, let's just use r9 which still holds the original tmp pointer!
	# r9 was not modified. Let me check: r9 = tmp. Yes, r9 is still the original.
	movq    %r9, %rcx       # rcx = tmp pointer (original)

	# i counter (0..m-1)
	movq    %r12, %rdx      # d = m

	# Stride for A: n*8
	movq    %r13, %r8
	salq    $3, %r8         # r8 = n*8

	# Vectorized loop: 4 doubles at a time over i
	# Load A[i][j], A[i+1][j], A[i+2][j], A[i+3][j] - these are strided!
	# We cannot simply use vmovupd for strided loads. We need to load each element.
	# So for step 2, the vectorization is over the i dimension, but the A loads are strided.
	# This means we can't easily vectorize the A loads. We'll do scalar for A, but can vectorize tmp?
	# No, we need to multiply A[i][j] * tmp[i] for each i, and these are independent.
	# We can process 4 i's at a time, loading 4 A values (strided) and 4 tmp values (contiguous).
	# For the strided A loads, we'll load them individually or use gather.
	# Let's use scalar loads for A and vector for tmp, then multiply element-wise?
	# Actually, we need to compute sum of A[i][j]*tmp[i] for i=0..m-1.
	# We can unroll by 4: for k=0..3, load A[(j_base + k)][j] and tmp[k], multiply, accumulate.
	# But the A values are not contiguous. Let's just do a scalar inner loop for step 2.
	# Or we can use a different vectorization: accumulate 4 partial sums in 4 YMM registers?
	# That would be complex. Let's just do scalar for step 2 for simplicity,
	# or we can vectorize the tmp loads and scalar A loads.

	# Actually, let's do scalar inner loop for step 2 since the A access is strided.
L_step2_scalar:
	cmpq    $0, %rdx
	je      L_step2_store

	vmovsd  0(%rbx), %xmm1
	vmovsd  0(%rcx), %xmm2
	vmulsd  %xmm2, %xmm1
	vaddsd  %xmm1, %xmm0

	addq    %r8, %rbx       # rbx += n*8
	addq    $8, %rcx        # rcx += 8
	decq    %rdx
	jmp     L_step2_scalar

L_step2_store:
	# Store to y[j]
	vmovsd  %xmm0, (%r10)
	addq    $8, %r10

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
