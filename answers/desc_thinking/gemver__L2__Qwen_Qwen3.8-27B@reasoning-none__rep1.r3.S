	.text
	.globl gemver
	.type gemver, @function

# Function:
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 ABI argument mapping:
#   %rdi  = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rsi  = A
#   %rdx  = u1
#   %rcx  = v1
#   %r8   = u2
#   %r9   = v2
#   [rsp+8]  = w (first stack argument after the 6 integer registers)
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

# Callee-saved register allocation:
#   %rbx  = n
#   %r12  = A
#   %r13  = u1
#   %r14  = v1
#   %r15  = u2
#   %r8   = v2
#   %r9   = w
#   %r10  = x
#   %r11  = y
#   %rdi  = z
#   %xmm0 = alpha (preserved)
#   %xmm1 = beta  (preserved)

# Temporal GPRs: %rax, %rcx, %rdx, %rsi
# Temporal XMMs: %xmm2 - %xmm5

gemver:
	# --- Prologue ---
	# Save the frame pointer and set up the frame
	pushq	%rbp
	movq	%rsp, %rbp
	
	# Allocate stack space for the arguments that were on the stack
	# We need to access y and z which are at [rbp+12] and [rbp+20]
	# (since rbp points to the saved rbp, and the caller's stack frame follows)
	
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Save arguments into callee-saved registers
	movq	%rdi, %rbx        # rbx = n
	movq	%rsi, %r12        # r12 = A
	movq	%rdx, %r13        # r13 = u1
	movq	%rcx, %r14        # r14 = v1
	movq	%r8,  %r15        # r15 = u2
	movq	%r9,  %r8         # r8  = v2 (already correct, but explicit)
	
	# Load w, x, y, z from the stack
	# The calling convention passes w at [rsp_original + 8]
	# Since we pushed rbp and then 9 more registers, we need to be careful.
	# Let's use rbp to access the original stack arguments.
	# At function entry:
	#   [rbp+0]  = saved rbp
	#   [rbp+8]  = return address
	#   [rbp+16] = w (1st stack arg)
	#   [rbp+24] = x (2nd stack arg)
	#   [rbp+32] = y (3rd stack arg)
	#   [rbp+40] = z (4th stack arg)
	
	movq	16(%rbp), %r9      # r9  = w
	movq	24(%rbp), %r10     # r10 = x
	movq	32(%rbp), %r11     # r11 = y
	movq	40(%rbp), %rdi     # rdi = z
	# xmm0 = alpha, xmm1 = beta (already in registers)

	# --- Step 1: A += u1*v1^T + u2*v2^T ---
	# for i in 0..n-1:
	#   for j in 0..n-1:
	#     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %rax            # i = 0
.Lstep1_i:
	cmpq	%rbx, %rax
	je	.Lstep2_start
	# Load u1[i] and u2[i]
	movq	%rax, %rcx
	shlq	$3, %rcx
	movsd	(%r13, %rcx), %xmm2   # xmm2 = u1[i]
	movsd	(%r15, %rcx), %xmm3   # xmm3 = u2[i]
	# Compute row pointer: A + i*n*8
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	movq	%r12, %rsi
	addq	%rcx, %rsi              # rsi = &A[i*n]
	# Inner loop over j
	movq	$0, %rdx               # j = 0
.Lstep1_j:
	cmpq	%rbx, %rdx
	je	.Lstep1_i_next
	# Load v1[j] and v2[j]
	movq	%rdx, %rcx
	shlq	$3, %rcx
	movsd	(%r14, %rcx), %xmm4   # xmm4 = v1[j]
	movsd	(%r8,  %rcx), %xmm5   # xmm5 = v2[j]
	# Compute u1[i]*v1[j] + u2[i]*v2[j]
	mulpd	%xmm2, %xmm4          # xmm4 = u1[i]*v1[j]
	mulpd	%xmm3, %xmm5          # xmm5 = u2[i]*v2[j]
	addpd	%xmm5, %xmm4          # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
	# A[i*n+j] += xmm4
	movq	%rdx, %rcx
	shlq	$3, %rcx
	movsd	(%rsi, %rcx), %xmm5
	addpd	%xmm4, %xmm5
	movsd	%xmm5, (%rsi, %rcx)
	# j++
	incq	%rdx
	jmp	.Lstep1_j
.Lstep1_i_next:
	incq	%rax
	jmp	.Lstep1_i

	# --- Step 2: x += beta * A^T * y + z ---
	# for i in 0..n-1:
	#   sum = 0
	#   for j in 0..n-1:
	#     sum += A[j*n+i] * y[j]
	#   x[i] += beta * sum + z[i]
.Lstep2_start:
	movq	$0, %rax              # i = 0
.Lstep2_i:
	cmpq	%rbx, %rax
	je	.Lstep3_start
	# Precompute i*8 for column access
	movq	%rax, %rcx
	shlq	$3, %rcx
	movq	%rcx, %rsi           # rsi = i*8 (column offset in bytes)
	# Accumulator
	pxor	%xmm2, %xmm2        # xmm2 = 0.0 (sum)
	# Inner loop over j
	movq	$0, %rdx             # j = 0
.Lstep2_j:
	cmpq	%rbx, %rdx
	je	.Lstep2_i_next
	# Load A[j*n+i]: address = A + j*n*8 + i*8
	movq	%rdx, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	addq	%rsi, %rcx
	movsd	(%r12, %rcx), %xmm3 # xmm3 = A[j*n+i]
	# Load y[j]
	movq	%rdx, %rcx
	shlq	$3, %rcx
	movsd	(%r11, %rcx), %xmm4 # xmm4 = y[j]
	# sum += A[j*n+i] * y[j]
	mulpd	%xmm3, %xmm4        # xmm4 = A[j*n+i] * y[j]
	addpd	%xmm4, %xmm2        # xmm2 += xmm4
	# j++
	incq	%rdx
	jmp	.Lstep2_j
.Lstep2_i_next:
	# x[i] += beta * sum + z[i]
	# beta * sum
	movq	%rax, %rcx
	shlq	$3, %rcx
	mulpd	%xmm1, %xmm2        # xmm2 = beta * sum
	# Load z[i]
	movsd	(%rdi, %rcx), %xmm3 # xmm3 = z[i]
	addpd	%xmm3, %xmm2        # xmm2 = beta*sum + z[i]
	# x[i] += xmm2
	movsd	(%r10, %rcx), %xmm3 # xmm3 = x[i]
	addpd	%xmm2, %xmm3        # xmm3 = x[i] + beta*sum + z[i]
	movsd	%xmm3, (%r10, %rcx)
	# i++
	incq	%rax
	jmp	.Lstep2_i

	# --- Step 3: w += alpha * A * x ---
	# for i in 0..n-1:
	#   sum = 0
	#   for j in 0..n-1:
	#     sum += A[i*n+j] * x[j]
	#   w[i] += alpha * sum
.Lstep3_start:
	movq	$0, %rax              # i = 0
.Lstep3_i:
	cmpq	%rbx, %rax
	je	.Lepilogue
	# Compute row pointer: A + i*n*8
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	movq	%r12, %rsi
	addq	%rcx, %rsi            # rsi = &A[i*n]
	# Accumulator
	pxor	%xmm2, %xmm2         # xmm2 = 0.0 (sum)
	# Inner loop over j
	movq	$0, %rdx              # j = 0
.Lstep3_j:
	cmpq	%rbx, %rdx
	je	.Lstep3_i_next
	# Load A[i*n+j]
	movq	%rdx, %rcx
	shlq	$3, %rcx
	movsd	(%rsi, %rcx), %xmm3  # xmm3 = A[i*n+j]
	# Load x[j]
	movq	%rdx, %rcx
	shlq	$3, %rcx
	movsd	(%r10, %rcx), %xmm4  # xmm4 = x[j]
	# sum += A[i*n+j] * x[j]
	mulpd	%xmm3, %xmm4         # xmm4 = A[i*n+j] * x[j]
	addpd	%xmm4, %xmm2         # xmm2 += xmm4
	# j++
	incq	%rdx
	jmp	.Lstep3_j
.Lstep3_i_next:
	# w[i] += alpha * sum
	movq	%rax, %rcx
	shlq	$3, %rcx
	mulpd	%xmm0, %xmm2         # xmm2 = alpha * sum
	# w[i] += xmm2
	movsd	(%r9, %rcx), %xmm3   # xmm3 = w[i]
	addpd	%xmm2, %xmm3         # xmm3 = w[i] + alpha*sum
	movsd	%xmm3, (%r9, %rcx)
	# i++
	incq	%rax
	jmp	.Lstep3_i

	# --- Epilogue ---
.Lepilogue:
	# Restore callee-saved registers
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

	.size gemver, .-gemver
