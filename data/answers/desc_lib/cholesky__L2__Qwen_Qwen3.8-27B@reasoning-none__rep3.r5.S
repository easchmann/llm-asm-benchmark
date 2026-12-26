	.file	"cholesky.S"
	.text
	.globl	cholesky
	.type	cholesky, @function

# 8 bytes of zero for double
	.section .rodata
.Lzero:
	.value	8, .double 0.0
	.section .text

cholesky:
.LFB0:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Save caller-saved xmm registers (xmm0-xmm15)
	subq	$128, %rsp
	movaps	%xmm0, 0(%rsp)
	movaps	%xmm1, 16(%rsp)
	movaps	%xmm2, 32(%rsp)
	movaps	%xmm3, 48(%rsp)
	movaps	%xmm4, 64(%rsp)
	movaps	%xmm5, 80(%rsp)
	movaps	%xmm6, 96(%rsp)
	movaps	%xmm7, 112(%rsp)

	movq	%rdi, %r15      # n
	movq	%rsi, %r14      # A (base pointer)

	# k loop: k = 0 to n-1
	movq	$0, %r12        # k

.Lk_loop:
	cmpq	%r15, %r12
	jge	.Ldone

	# --- Step 1: compute s = A[k][k] - sum_{j=0}^{k-1} A[k][j]^2 ---

	# Compute base offset for row k: k*n
	movq	%r15, %rbx
	imulq	%r12, %rbx         # rbx = k * n

	# Compute index of A[k][k] = k*n + k
	movq	%r15, %r13
	incq	%r13                  # r13 = n+1
	imulq	%r12, %r13          # r13 = k*(n+1)
	leaq	(%r14,%r13,8), %r13  # r13 = &A[k][k]

	# Load A[k][k]
	movsd	0(%r13), %xmm0       # xmm0 = A[k][k]

	# Sum of squares: sum_sq = 0.0
	movsd	.Lzero(%rip), %xmm2  # xmm2 = 0.0
	movq	$0, %r11              # j counter

.Lsum_sq_loop:
	cmpq	%r12, %r11
	jge	.Lend_sum_sq
	# idx = k*n + j
	movq	%rbx, %rax           # rax = k*n
	addq	%r11, %rax           # rax = k*n + j
	leaq	(%r14,%rax,8), %rax
	movsd	0(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	incq	%r11
	jmp	.Lsum_sq_loop
.Lend_sum_sq:

	# xmm0 = A[k][k], xmm2 = sum_sq
	# val = A[k][k] - sum_sq
	subsd	%xmm2, %xmm0

	# Check if val <= 0 (not positive definite)
	# Use ucomisd to compare xmm0 with 0.0
	movsd	.Lzero(%rip), %xmm1
	ucomisd	%xmm1, %xmm0    # compare xmm1 (0.0) with xmm0 (val)
	# After ucomisd: if xmm0 > xmm1 (val > 0): CF=0, ZF=0, SF=0
	#                 if xmm0 == xmm1 (val == 0): ZF=1
	#                 if xmm0 < xmm1 (val < 0): CF=1
	#                 if NaN: PF=1
	# val > 0 iff CF=0 and ZF=0
	# val <= 0 iff CF=1 or ZF=1

	# If val <= 0, return k+1
	jbe	.Lval_not_pos      # jump if CF=1 or ZF=1 (val <= 0 or NaN)

	# val > 0, continue

	# Save val
	movapd	%xmm0, %xmm1   # xmm1 = val

	# Compute L[k][k] = sqrt(val)
	sqrtsd	%xmm1, %xmm1   # xmm1 = sqrt(val) = L[k][k]
	movsd	%xmm1, 0(%r13)  # Store L[k][k] into A[k][k]

	# Save L[k][k] in a register for division later
	movapd	%xmm1, %xmm5   # xmm5 = L[k][k]

	# Save k*n for inner loops
	movq	%rbx, %r9        # r9 = k*n

	# --- Step 2: for i = k+1 to n-1, compute L[i][k] ---
	# L[i][k] = (A[i][k] - sum_{j=0}^{k-1} L[i][j] * L[k][j]) / L[k][k]
	# L[i][j] for j < k are stored in A[i][j] (already computed)
	# L[k][j] for j < k are stored in A[k][j] (already computed)
	# A[i][k] is the original value before this step

	# For each i from k+1 to n-1:
	movq	%r12, %r10           # r10 = i, start at k+1
	incq	%r10

.Li_loop:
	cmpq	%r15, %r10
	jge	.Lnext_k

	# Compute row i base: i * n
	movq	%r15, %rbx
	imulq	%r10, %rbx           # rbx = i * n

	# sum = 0.0
	movsd	.Lzero(%rip), %xmm3  # xmm3 = 0.0 (accumulator)
	movq	$0, %r11              # j counter

.Lj_loop:
	cmpq	%r12, %r11
	jge	.Lend_j_loop
	# Load A[i][j] = A + (i*n + j)*8
	movq	%rbx, %rax           # rax = i*n
	addq	%r11, %rax           # rax = i*n + j
	leaq	(%r14,%rax,8), %rax  # rax = &A[i][j]
	movsd	0(%rax), %xmm2       # xmm2 = A[i][j] = L[i][j]

	# Load A[k][j] = A + (k*n + j)*8
	movq	%r9, %r8            # r8 = k*n
	addq	%r11, %r8           # r8 = k*n + j
	leaq	(%r14,%r8,8), %r8  # r8 = &A[k][j]
	movsd	0(%r8), %xmm4       # xmm4 = A[k][j] = L[k][j]

	mulsd	%xmm4, %xmm2
	addsd	%xmm2, %xmm3

	incq	%r11
	jmp	.Lj_loop
.Lend_j_loop:

	# xmm3 = sum_{j=0}^{k-1} A[i][j] * A[k][j]
	# Load A[i][k] (original)
	# offset = i*n + k
	movq	%rbx, %rax           # rax = i*n
	addq	%r12, %rax           # rax = i*n + k
	leaq	(%r14,%rax,8), %rax  # rax = &A[i][k]
	movsd	0(%rax), %xmm2       # xmm2 = A[i][k]

	# L[i][k] = (A[i][k] - sum) / L[k][k]
	subsd	%xmm3, %xmm2         # xmm2 = A[i][k] - sum
	divsd	%xmm5, %xmm2         # xmm2 = (A[i][k] - sum) / L[k][k]

	# Store L[i][k] into A[i][k]
	movsd	%xmm2, 0(%rax)

	# Next i
	incq	%r10
	jmp	.Li_loop

.Lnext_k:
	incq	%r12
	jmp	.Lk_loop

.Lval_not_pos:
	# Return k+1
	lea	1(%r12), %rax
	jmp	.Ldone

.Ldone:
	# Restore
	movaps	0(%rsp), %xmm0
	movaps	16(%rsp), %xmm1
	movaps	32(%rsp), %xmm2
	movaps	48(%rsp), %xmm3
	movaps	64(%rsp), %xmm4
	movaps	80(%rsp), %xmm5
	movaps	96(%rsp), %xmm6
	movaps	112(%rsp), %xmm7
	addq	$128, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cholesky, .-cholesky
