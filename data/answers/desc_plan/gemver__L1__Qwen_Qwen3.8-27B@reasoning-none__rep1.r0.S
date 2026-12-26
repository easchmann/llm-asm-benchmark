	.text
	.globl gemver
	.p2align 4

/*
gemver(long n, double alpha, double beta, double *A,
       const double *u1, const double *v1, const double *u2,
       const double *v2, double *w, double *x,
       const double *y, const double *z)

Arguments (System V ABI):
  %rdi = n
  %xmm0 = alpha (double in %esi? No, doubles in xmm0, xmm1 for first two)
  Actually:
  %rdi = n
  %rsi = alpha (as double, but passed in xmm0? No, integer args in GPRs, float in XMMs)
  Let me re-check System V ABI for x86-64:
  - integer/pointer args: %rdi, %rsi, %rdx, %rcx, %r8, %r9
  - floating point args: %xmm0, %xmm1, %xmm2, ...
  
  But the function signature is:
  void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
  
  Argument order:
  1. n (long) -> %rdi
  2. alpha (double) -> %xmm0
  3. beta (double) -> %xmm1
  4. A (double*) -> %rcx
  5. u1 (const double*) -> %r8
  6. v1 (const double*) -> %r9
  7. u2 (const double*) -> stack [%rsp+8]
  8. v2 (const double*) -> stack [%rsp+16]
  9. w (double*) -> stack [%rsp+24]
  10. x (double*) -> stack [%rsp+32]
  11. y (const double*) -> stack [%rsp+40]
  12. z (const double*) -> stack [%rsp+48]
*/

gemver:
	# Prologue
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp
	
	# Save arguments
	movq    %rdi, %r12          # n
	movsd   %xmm0, -8(%rbp)     # alpha
	movsd   %xmm1, -16(%rbp)    # beta
	movq    %rcx, %r13          # A
	movq    %r8,  %r14          # u1
	movq    %r9,  %r15          # v1
	movq    8(%rbp), %rbx       # u2
	movq    16(%rbp), %r8       # v2
	movq    24(%rbp), %r9       # w
	movq    32(%rbp), %rcx      # x
	movq    40(%rbp), %rsi      # y
	movq    48(%rbp), %rdx      # z
	
	# We need to compute n*8 for strides
	# Save n in a register we can use
	movq    %r12, %rax
	movq    %rax, %r10           # save n in r10 for repeated use

	# Phase 1: Update A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# Loop over i
	# For each i, loop over j
	# Vectorize j loop by 8

	# We'll use rax as loop counter for i
	movq    $0, %rax              # i = 0
.Lp1_i:
	cmpq    %r10, %rax
	jge     .Lp1_done             # if i >= n, done

	# Load u1[i] and u2[i]
	movsd   (%r14, %rax, 8), %xmm0   # u1[i]
	movsd   (%rbx, %rax, 8), %xmm1   # u2[i]

	# Broadcast u1[i] and u2[i] to ymm registers
	vbroadcastsd  (%r14, %rax, 8), %ymm0   # ymm0 = u1[i]
	vbroadcastsd  (%rbx, %rax, 8), %ymm1   # ymm1 = u2[i]

	# j loop for row i
	movq    $0, %rdx              # j = 0
.Lp1_j_vec:
	# Check if we have at least 8 elements remaining
	movq    %rdx, %rcx
	addq    $7, %rcx
	cmpq    %r10, %rcx
	jg      .Lp1_j_tail           # if j+7 >= n, go to tail

	# Load v1[j..j+7] and v2[j..j+7]
	vmovapd   (%r15, %rdx, 8), %ymm2   # v1[j..j+7]
	vmovapd   (%r8,  %rdx, 8), %ymm3   # v2[j..j+7]

	# Compute u1[i]*v1[j..j+7] + u2[i]*v2[j..j+7]
	vmulpd    %ymm2, %ymm0, %ymm4   # u1[i] * v1[j..j+7]
	vmulpd    %ymm3, %ymm1, %ymm5   # u2[i] * v2[j..j+7]
	vaddpd    %ymm5, %ymm4, %ymm4   # sum

	# Load A[i][j..j+7], add, store
	# A + i*n*8 + j*8
	leaq      (%r13, %rax, 8), %r11  # A + i*8 ... wait, need i*n*8
	# Let me compute base for row i of A
	movq      %r10, %rax
	mulq      %r13, %rax              # This is wrong, r13 is A pointer

	# I need to be more careful. Let me use a separate register for A row base.
	# Let's redo the address calculation properly.
	# A[i][j] is at A + i*n + j (in doubles), so byte offset = (i*n + j) * 8

	# Let me use r11 for A row base
	movq      %r12, %r11              # n
	mulq      %rax, %r11              # r11 = i*n (in doubles)
	leaq      (%r13, %r11, 8), %r11   # r11 = A + i*n*8 (byte address of row i)

	# Now load A row i, columns j..j+7
	vmovapd   (%r11, %rdx, 8), %ymm6   # A[i][j..j+7]
	vaddpd    %ymm4, %ymm6, %ymm6      # A + u1*v1 + u2*v2
	vmovapd   %ymm6, (%r11, %rdx, 8)   # store back

	addq      $8, %rdx
	jmp     .Lp1_j_vec

.Lp1_j_tail:
	# Scalar tail for j loop
.Lp1_j_scalar:
	cmpq    %r10, %rdx
	jge     .Lp1_next_i

	# Compute A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movsd   (%r15, %rdx, 8), %xmm2   # v1[j]
	movsd   (%r8,  %rdx, 8), %xmm3   # v2[j]
	mulsd   %xmm2, %xmm0, %xmm4       # u1[i] * v1[j]
	mulsd   %xmm3, %xmm1, %xmm5       # u2[i] * v2[j]
	addsd   %xmm5, %xmm4, %xmm4       # sum
	movsd   (%r11, %rdx, 8), %xmm6    # A[i][j]
	addsd   %xmm4, %xmm6, %xmm6       # A + sum
	movsd   %xmm6, (%r11, %rdx, 8)    # store

	addq    $1, %rdx
	jmp     .Lp1_j_scalar

.Lp1_next_i:
	addq    $1, %rax                  # i++
	jmp     .Lp1_i

.Lp1_done:

	# Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
	# We need to compute column sums. 
	# For each i, sum over j of A[j][i] * y[j]
	# A is row-major, so A[j][i] = A + j*n + i
	# This is a strided access. Let's loop over i, and for each i, loop over j.
	# Alternatively, we can vectorize over i by processing 8 columns at a time,
	# but the accumulation is over j for each i.
	
	# Let me think about this differently. For a fixed j, we can update all x[i] 
	# by x[i] += beta * A[j][i] * y[j]. But the formula is x[i] += beta * sum_j A[j][i]*y[j],
	# so we can accumulate over j for each i, or accumulate over i for each j.
	# The latter (accumulate over i for each j) allows vectorization over i.
	
	# Let's do: for each j, for each i, x[i] += beta * A[j][i] * y[j]
	# But we need to be careful: we're updating x in place, and we use A which was updated in phase 1.
	# This is fine since the formula uses the updated A.

	# Actually, let's vectorize over i. For each j:
	#   y_j = y[j]
	#   for i in 0..n-1 (vectorized by 8):
	#     x[i..i+7] += beta * A[j][i..i+7] * y_j

	# But we also need to add z[i] to x[i] later. Let me keep that separate.

	# Let's use this approach:
	# for j = 0 to n-1:
	#   y_j = y[j]
	#   row_j = A + j*n
	#   for i = 0 to n-1 (vectorized):
	#     x[i..i+7] += beta * y_j * A[j][i..i+7]

	movsd   -16(%rbp), %xmm0          # load beta
	vbroadcastsd  -16(%rbp), %ymm0     # ymm0 = beta

	# j outer loop
	movq    $0, %rax                   # j = 0
.Lp2_j:
	cmpq    %r10, %rax
	jge     .Lp2_done

	movsd   (%rsi, %rax, 8), %xmm1     # y[j]
	vbroadcastsd  (%rsi, %rax, 8), %ymm1  # ymm1 = y[j]

	# i inner loop (vectorized)
	movq    $0, %rdx                   # i = 0
.Lp2_i_vec:
	movq    %rdx, %rcx
	addq    $7, %rcx
	cmpq    %r10, %rcx
	jg      .Lp2_i_tail

	# Load A[j][i..i+7]
	# A + j*n*8 + i*8
	movq    %r12, %r11                 # n
	mulq    %rax, %r11                 # j*n
	leaq    (%r13, %r11, 8), %r11      # A + j*n*8

	vmovapd (%r11, %rdx, 8), %ymm2     # A[j][i..i+7]
	vmulpd  %ymm2, %ymm1, %ymm2        # A[j][i..i+7] * y[j]
	vmulpd  %ymm2, %ymm0, %ymm2        # * beta

	# Load x[i..i+7], add, store
	vmovapd (%rcx, %rdx, 8), %ymm3     # x[i..i+7]
	vaddpd  %ymm3, %ymm2, %ymm2        # x + beta*y*A
	vmovapd %ymm2, (%rcx, %rdx, 8)     # store x

	addq    $8, %rdx
	jmp     .Lp2_i_vec

.Lp2_i_tail:
.Lp2_i_scalar:
	cmpq    %r10, %rdx
	jge     .Lp2_next_j

	# Scalar: x[i] += beta * y[j] * A[j][i]
	movsd   (%r11, %rdx, 8), %xmm2     # A[j][i]
	mulsd   %xmm2, %xmm1, %xmm2        # A * y[j]
	mulsd   %xmm2, %xmm0, %xmm2        # * beta
	movsd   (%rcx, %rdx, 8), %xmm3     # x[i]
	addsd   %xmm3, %xmm2, %xmm2        # x + ...
	movsd   %xmm2, (%rcx, %rdx, 8)     # store

	addq    $1, %rdx
	jmp     .Lp2_i_scalar

.Lp2_next_j:
	addq    $1, %rax
	jmp     .Lp2_j

.Lp2_done:

	# Phase 3: x[i] += z[i]
	# Vectorized over i
	movq    $0, %rax                   # i = 0
.Lp3_vec:
	movq    %rax, %rcx
	addq    $7, %rcx
	cmpq    %r10, %rcx
	jg      .Lp3_tail

	vmovapd (%rcx, %rax, 8), %ymm0     # x[i..i+7]
	vmovapd (%rdx, %rax, 8), %ymm1     # z[i..i+7]
	vaddpd  %ymm1, %ymm0, %ymm0
	vmovapd %ymm0, (%rcx, %rax, 8)

	addq    $8, %rax
	jmp     .Lp3_vec

.Lp3_tail:
.Lp3_scalar:
	cmpq    %r10, %rax
	jge     .Lp3_done
	movsd   (%rcx, %rax, 8), %xmm0     # x[i]
	movsd   (%rdx, %rax, 8), %xmm1     # z[i]
	addsd   %xmm1, %xmm0, %xmm0
	movsd   %xmm0, (%rcx, %rax, 8)
	addq    $1, %rax
	jmp     .Lp3_scalar

.Lp3_done:

	# Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
	# For each i, compute dot product of row i of A with x, multiply by alpha, add to w[i]
	# Vectorize over j (columns) for each i.

	movsd   -8(%rbp), %xmm0            # alpha
	vbroadcastsd  -8(%rbp), %ymm0       # ymm0 = alpha

	movq    $0, %rax                   # i = 0
.Lp4_i:
	cmpq    %r10, %rax
	jge     .Lp4_done

	# Set up accumulator for dot product
	vorpd   %ymm0, %ymm1, %ymm1        # ymm1 = 0 (accumulator)

	movq    $0, %rdx                   # j = 0
.Lp4_j_vec:
	movq    %rdx, %rcx
	addq    $7, %rcx
	cmpq    %r10, %rcx
	jg      .Lp4_j_tail

	# Load A[i][j..j+7]
	movq    %r12, %r11                 # n
	mulq    %rax, %r11                 # i*n
	leaq    (%r13, %r11, 8), %r11      # A + i*n*8

	vmovapd (%r11, %rdx, 8), %ymm2     # A[i][j..j+7]
	vmovapd (%rcx, %rdx, 8), %ymm3     # x[j..j+7]
	vmulpd  %ymm3, %ymm2, %ymm2        # A * x
	vaddpd  %ymm2, %ymm1, %ymm1        # accumulate

	addq    $8, %rdx
	jmp     .Lp4_j_vec

.Lp4_j_tail:
.Lp4_j_scalar:
	cmpq    %r10, %rdx
	jge     .Lp4_compute_w

	# Scalar tail for dot product
	movsd   (%r11, %rdx, 8), %xmm2     # A[i][j]
	movsd   (%rcx, %rdx, 8), %xmm3     # x[j]
	mulsd   %xmm3, %xmm2, %xmm2        # A * x
	addsd   %xmm2, %xmm1, %xmm1        # accumulate into lower part of xmm1
	addq    $1, %rdx
	jmp     .Lp4_j_scalar

.Lp4_compute_w:
	# Horizontal sum of ymm1 (8 doubles) to get scalar sum
	# ymm1 has 8 doubles. Let's sum them.
	vmovapd %ymm1, %xmm4
	vshufpd $0x1, %xmm4, %xmm4, %xmm4   # swap lanes: [a2,a3,a0,a1]
	vaddpd  %xmm4, %xmm4, %xmm4         # [a0+a2, a1+a3, a0+a2, a1+a3]
	vshufpd $0x1, %xmm4, %xmm4, %xmm4   # swap: [a1+a3, a0+a2, a1+a3, a0+a2]
	vaddpd  %xmm4, %xmm4, %xmm4         # [sum, sum, sum, sum] where sum = a0+a1+a2+a3 (for 4 doubles)

	# Wait, this only sums 4 doubles from the lower 128 bits. I need to sum all 8.
	# Let me redo: extract upper 128 bits too.
	
	# Actually, let me use a different approach.
	# Sum 8 doubles in ymm1:
	vextractf128  $1, %ymm1, %xmm5      # upper 4 doubles
	vaddpd  %xmm5, %xmm4, %xmm4         # But xmm4 was modified... Let me redo this properly.

	# Let me restart the horizontal sum:
	vmovapd %ymm1, %xmm4                 # lower 4 doubles
	vextractf128 $1, %ymm1, %xmm5        # upper 4 doubles
	vaddpd  %xmm5, %xmm4, %xmm4         # 8 doubles -> 4 sums of pairs: [a0+a4, a1+a5, a2+a6, a3+a7]
	vshufpd $0x1, %xmm4, %xmm4, %xmm4   # [a2+a6, a3+a7, a0+a4, a1+a5]
	vaddpd  %xmm4, %xmm4, %xmm4         # [a0+a1+a2+a3+a4+a5+a6+a7] (all same)

	# Now xmm4 has the total sum in all 4 elements.
	# Multiply by alpha
	mulsd   %xmm0, %xmm4, %xmm4

	# Add to w[i]
	# w is in %r9
	movsd   (%r9, %rax, 8), %xmm5
	addsd   %xmm5, %xmm4, %xmm4
	movsd   %xmm4, (%r9, %rax, 8)

	addq    $1, %rax
	jmp     .Lp4_i

.Lp4_done:

	# Epilogue
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .note.GNU-stack,"",@progbits
