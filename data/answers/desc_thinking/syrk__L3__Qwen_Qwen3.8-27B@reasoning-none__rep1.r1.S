	.text
	.globl syrk
	.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V x86-64 ABI:
#   %rdi = n
#   %rsi = m
#   %rdx = alpha (as a double in %rdx)
#   %rcx = beta (as a double in %rcx)
#   %r8  = C pointer
#   %r9  = A pointer

syrk:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Save arguments to callee-saved registers
	movq    %rdi, %r12      # r12 = n
	movq    %rsi, %r13      # r13 = m
	movq    %r8, %r14       # r14 = C pointer
	movq    %r9, %r15       # r15 = A pointer

	# Load alpha and beta from integer registers to XMM registers
	movsd   %rdx, %xmm0     # xmm0 = alpha
	movsd   %rcx, %xmm1     # xmm1 = beta

	# Outer loop: i from 0 to n-1
	movq    $0, %rax        # i = 0
.L_i_loop:
	cmpq    %r12, %rax      # if i >= n, exit
	je      .L_done

	# For each i, process j from 0 to i
	movq    $0, %rbx        # j = 0
.L_j_loop:
	cmpq    %rax, %rbx      # if j > i, exit j loop
	ja      .L_next_i

	# Compute pointers:
	# A[i] is at r15 + i * m * 8
	# A[j] is at r15 + j * m * 8
	# C[i][j] is at r14 + (i * n + j) * 8

	# Compute &A[i][0]
	movq    %rax, %r8
	imulq   %r13, %r8       # r8 = i * m
	shlq    $3, %r8          # r8 = i * m * 8
	addq    %r15, %r8        # r8 = &A[i][0]

	# Compute &A[j][0]
	movq    %rbx, %r9
	imulq   %r13, %r9       # r9 = j * m
	shlq    $3, %r9          # r9 = j * m * 8
	addq    %r15, %r9        # r9 = &A[j][0]

	# Compute &C[i][j]
	movq    %rax, %r11
	imulq   %r12, %r11      # r11 = i * n
	addq    %rbx, %r11       # r11 = i * n + j
	shlq    $3, %r11         # r11 = (i*n + j) * 8
	addq    %r14, %r11       # r11 = &C[i][j]

	# Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
	pxor    %xmm2, %xmm2     # xmm2 = 0.0 (accumulator)

	movq    %r13, %rcx       # rcx = m (inner loop counter)

.L_k_loop:
	movsd   (%r8), %xmm3     # xmm3 = A[i][k]
	mulsd   (%r9), %xmm3     # xmm3 = A[i][k] * A[j][k]
	addsd   %xmm3, %xmm2     # xmm2 += A[i][k] * A[j][k]

	addq    $8, %r8
	addq    $8, %r9
	decq    %rcx
	jnz     .L_k_loop

	# Now xmm2 = dot product
	# C[i][j] = beta * C[i][j] + alpha * dot
	movsd   (%r11), %xmm3    # xmm3 = C[i][j]
	mulsd   %xmm1, %xmm3     # xmm3 = beta * C[i][j]
	mulsd   %xmm0, %xmm2     # xmm2 = alpha * dot
	addsd   %xmm3, %xmm2     # xmm2 = beta*C[i][j] + alpha*dot
	movsd   %xmm2, (%r11)    # store back to C[i][j]

	# Increment j
	incl    %rbx
	jmp     .L_j_loop

.L_next_i:
	# Increment i
	incl    %rax
	jmp     .L_i_loop

.L_done:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size syrk, .-syrk
