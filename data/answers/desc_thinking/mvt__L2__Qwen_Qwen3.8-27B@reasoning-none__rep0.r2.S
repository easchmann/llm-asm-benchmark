	.text
	.globl mvt
	.type mvt, @function

mvt:
	# System V AMD64 calling convention:
	# %rdi = n
	# %rsi = x1 (double*)
	# %rdx = x2 (double*)
	# %rcx = y_1 (const double*)
	# %r8  = y_2 (const double*)
	# %r9  = A (const double*)

	# Save callee-saved registers
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %r10
	pushq  %r11

	movq   %rdi, %rbx      # %rbx = n
	movq   %rsi, %r12      # %r12 = x1
	movq   %rdx, %r13      # %r13 = x2
	movq   %rcx, %r14      # %r14 = y_1
	movq   %r8,  %r15      # %r15 = y_2
	# %r9 = A

	testq  %rbx, %rbx
	jle    .mvt_done

	movq   $0, %rax        # %rax = i (outer loop index)

.mvt_outer:
	# i is in %rax
	# Compute start of row i in A: A[i*n]
	movq   %rax, %r10
	imulq  %rbx, %r10      # %r10 = i * n
	leaq   (%r9,%r10,8), %r10   # %r10 = &A[i*n] = pointer to start of row i

	# Initialize accumulators
	movsd  0.0(%rax), %xmm0  # dummy to set up, actually we want 0.0
	# Better approach: use xorps or set to 0
	pxor   %xmm0, %xmm0      # sum_x1 = 0
	pxor   %xmm1, %xmm1      # sum_x2 = 0

	movq   $0, %r8         # %r8 = j (inner loop index)

.mvt_inner:
	# j is in %r8
	# For x1: accumulate A[i][j] * y_1[j]
	# &A[i*n + j] = %r10 + j*8
	movsd  (%r10,%r8,8), %xmm2
	# &y_1[j] = %r14 + j*8
	movsd  (%r14,%r8,8), %xmm3
	mulsd  %xmm3, %xmm2
	addsd  %xmm2, %xmm0

	# For x2: accumulate A[j][i] * y_2[j]
	# &A[j*n + i] = A + (j*n + i)*8
	movq   %r8, %r11
	imulq  %rbx, %r11      # %r11 = j * n
	addq   %rax, %r11       # %r11 = j*n + i
	leaq   (%r9,%r11,8), %r11   # %r11 = &A[j*n + i]
	movsd  (%r11), %xmm4
	# &y_2[j] = %r15 + j*8
	movsd  (%r15,%r8,8), %xmm5
	mulsd  %xmm5, %xmm4
	addsd  %xmm4, %xmm1

	incq   %r8
	cmpq   %rbx, %r8
	jl     .mvt_inner

	# x1[i] += sum_x1
	leaq   (%r12,%rax,8), %r11
	movsd  (%r11), %xmm2
	addsd  %xmm0, %xmm2
	movsd  %xmm2, (%r11)

	# x2[i] += sum_x2
	leaq   (%r13,%rax,8), %r11
	movsd  (%r11), %xmm2
	addsd  %xmm1, %xmm2
	movsd  %xmm2, (%r11)

	incq   %rax
	cmpq   %rbx, %rax
	jl     .mvt_outer

.mvt_done:
	popq   %r11
	popq   %r10
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret

	.size mvt, .-mvt
