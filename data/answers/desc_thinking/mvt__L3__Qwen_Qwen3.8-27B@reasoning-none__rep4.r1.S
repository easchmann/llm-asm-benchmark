	.text
	.globl mvt
	.type mvt, @function
	.code 32

mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# System V ABI for x86-64 Linux:
	#   %rdi = n
	#   %rsi = x1
	#   %rdx = x2
	#   %rcx = y_1
	#   %r8  = y_2
	#   %r9  = A

	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r11      # n
	movq %rsi, %r12      # x1
	movq %rdx, %r13      # x2
	movq %rcx, %r14      # y_1
	movq %r8,  %r15      # y_2
	movq %r9,  %rbx      # A

	# n is in %r11
	testq %r11, %r11
	jle .Ldone

	# --- Compute x1[i] += sum_j A[i*n+j] * y_1[j] for i = 0..n-1 ---
	# r12 = x1, rbx = A, r14 = y_1, r11 = n

	movq $0, %r10        # row index i

.Lx1_loop:
	cmpq %r10, %r11
	je .Lx1_done

	# Compute dot product of row i of A with y_1
	# Row i starts at A + i * n * 8
	movq %r10, %rax
	imulq %r11, %rax
	shlq $3, %rax        # multiply by 8 for double
	addq %rbx, %rax      # rax = A + i * n * 8

	movq %r14, %rcx      # rcx = y_1

	# Initialize accumulator
	vxorpd %ymm0, %ymm0, %ymm0

	# Process n/8 chunks of 8 doubles each
	movq %r11, %r12
	shrq $3, %r12        # r12 = n / 8 (number of 8-element chunks)

.Lx1_inner:
	testq %r12, %r12
	je .Lx1_inner_done
	vmovupd (%rax), %ymm1
	addq $64, %rax
	vmovupd (%rcx), %ymm2
	addq $64, %rcx
	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0
	decq %r12
	jne .Lx1_inner

.Lx1_inner_done:
	# Handle remaining 0-7 elements
	movq %r11, %r8
	andq $7, %r8
	movq %r8, %r9
	jne .Lx1_rem_done

.Lx1_rem:
	testq %r9, %r9
	je .Lx1_rem_done
	vmovsd (%rax), %xmm1
	addq $8, %rax
	vmovsd (%rcx), %xmm2
	addq $8, %rcx
	vmulpd %xmm1, %xmm2, %xmm2
	# Add low double of xmm2 to ymm0
	vunpcklpd %xmm2, %xmm2, %xmm3
	vextractf128 $0, %xmm3, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0
	decq %r9
	jmp .Lx1_rem
.Lx1_rem_done:

	# x1[i] += sum from ymm0
	# x1[i] is at x1 + i*8
	movq %r10, %rax
	shlq $3, %rax
	addq %r12, %rax      # rax = x1 + i*8

	# Load current x1[i], add to ymm0
	vmovupd %ymm0, %ymm1
	vmovupd (%rax), %ymm2
	vaddpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%rax)

	incq %r10
	jmp .Lx1_loop

.Lx1_done:

	# --- Compute x2[i] += sum_j A[j*n+i] * y_2[j] for i = 0..n-1 ---
	# This is A^T * y_2
	# For each column index i:
	#   sum = 0
	#   for j = 0 to n-1:
	#     sum += A[j*n + i] * y_2[j]
	#   x2[i] += sum

	movq $0, %r10        # column index i

.Lx2_loop:
	cmpq %r10, %r11
	je .Ldone

	# Initialize accumulator
	vxorpd %xmm0, %xmm0, %xmm0

	movq $0, %r8         # j index
	movq %r15, %rcx      # rcx = y_2
	movq %rbx, %rax      # rax = A
	movq %r10, %rdx      # d = i

.Lx2_scalar:
	cmpq %r8, %r11
	je .Lx2_scalar_done

	# A[j*n + i]
	movq %r8, %r9
	imulq %r11, %r9
	shlq $3, %r9         # j * n * 8
	movq %rdx, %r10
	shlq $3, %r10        # i * 8
	addq %r9, %r10       # j*n*8 + i*8
	addq %rax, %r10      # A + j*n*8 + i*8

	vmovsd (%r10), %xmm1
	vmovsd (%rcx), %xmm2
	addq $8, %rcx
	vmulpd %xmm1, %xmm2, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0
	incq %r8
	jmp .Lx2_scalar

.Lx2_scalar_done:
	# x2[i] += sum from xmm0
	movq %r10, %rax      # i
	shlq $3, %rax
	addq %r13, %rax      # rax = x2 + i*8

	# Load current x2[i], add to xmm0
	vmovsd (%rax), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%rax)

	incq %r10
	jmp .Lx2_loop

.Ldone:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popl %rbp
	ret

	.size mvt, .-mvt
