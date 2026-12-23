	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	# Save callee-saved registers
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	# Set up local registers
	movq   %rdi, %r12     # n
	movq   %r9,  %r13     # A
	movq   %rsi, %r14     # x1
	movq   %rdx, %r15     # x2
	movq   %rcx, %r11     # y_1 (caller-saved, free to use)
	movq   %r8,  %r10     # y_2 (caller-saved, free to use)

	# Outer loop: i = 0 to n-1
	movq   $0, %rbx       # i = 0

.Louter_loop:
	cmpq   %r12, %rbx
	jge    .Louter_done

	# --- Compute sum1 = dot(A[i], y_1) ---
	# A[i] starts at A + i*n*8
	vzeroall %ymm0        # accumulator for sum1 (4 doubles)
	movq   %rbx, %rax
	mulq   %r12, %rax     # rax = i * n
	shlq   $3, %rax       # rax = i * n * 8
	addq   %r13, %rax     # rax = pointer to A[i][0]
	movq   %r12, %rcx     # j counter for temp1 (will use rcx as temp, but we saved y_1 in r11)
	movq   $0, %r9        # j = 0

.Ltemp1_vec_loop:
	cmpq   %r12, %r9
	jge    .Ltemp1_scalar
	# Check if we have at least 4 elements left
	addq   $4, %r9
	cmpq   %r12, %r9
	jg     .Ltemp1_scalar
	subq   $4, %r9

	# Load 4 doubles from A[i][j..j+3]
	vmovupd 16(%rax, %r9, 8), %ymm1
	# Wait, that's wrong. A[i][j] = A + (i*n + j)*8 = (A + i*n*8) + j*8
	# So the address is %rax + %r9*8
	vmovupd (%rax, %r9, 8), %ymm1
	# Load 4 doubles from y_1[j..j+3]
	vmovupd (%r11, %r9, 8), %ymm2
	# Multiply
	vmulpd   %ymm2, %ymm1, %ymm3
	# Add to accumulator
	vaddpd   %ymm3, %ymm0, %ymm0
	# Advance pointers
	addq   $4, %r9

	jmp    .Ltemp1_vec_loop

.Ltemp1_scalar:
	# Handle remaining elements
.Ltemp1_scalar_loop:
	cmpq   %r12, %r9
	jge    .Ltemp1_reduce
	# Load A[i][j]
	vmovsd  (%rax, %r9, 8), %xmm1
	# Load y_1[j]
	vmovsd  (%r11, %r9, 8), %xmm2
	# Multiply
	vmulpd  %xmm2, %xmm1, %xmm1
	# Add to accumulator (only low double)
	vaddsd  %xmm1, %ymm0, %ymm0
	addq   $1, %r9
	jmp    .Ltemp1_scalar_loop

.Ltemp1_reduce:
	# Reduce ymm0 to scalar
	# Extract high 128 bits
	vextractf128 $1, %ymm0, %xmm1
	# Add low and high
	vaddpd   %xmm1, %xmm0, %xmm0
	# Now xmm0 has [s0+s2, s1+s3]
	# Permute to get [s1+s3, s0+s2] in xmm1
	vpermilpd $1, %xmm0, %xmm1
	# Add the two doubles
	vaddsd   %xmm1, %xmm0, %xmm0
	# xmm0 now holds sum1
	# Update x1[i]
	vmovsd  (%r14, %rbx, 8), %xmm2
	vaddsd  %xmm0, %xmm2, %xmm2
	vmovsd  %xmm2, (%r14, %rbx, 8)

	# --- Compute sum2 = dot(column_i_of_A, y_2) ---
	# sum2 = sum_{j=0}^{n-1} A[j*n + i] * y_2[j]
	vxorps   %xmm1, %xmm1      # accumulator for sum2 = 0
	movq   $0, %r9             # j = 0

.Ltemp2_loop:
	cmpq   %r12, %r9
	jge    .Ltemp2_done
	# Address of A[j*n + i] = A + (j*n + i)*8
	movq   %r9, %rax
	mulq   %r12, %rax
	addq   %rbx, %rax
	shlq   $3, %rax
	addq   %r13, %rax
	# Load A[j*n + i]
	vmovsd  (%rax), %xmm2
	# Load y_2[j]
	vmovsd  (%r10, %r9, 8), %xmm3
	# Multiply
	vmulpd  %xmm3, %xmm2, %xmm2
	# Add to accumulator
	vaddsd  %xmm2, %xmm1, %xmm1
	addq   $1, %r9
	jmp    .Ltemp2_loop

.Ltemp2_done:
	# Update x2[i]
	vmovsd  (%r15, %rbx, 8), %xmm2
	vaddsd  %xmm1, %xmm2, %xmm2
	vmovsd  %xmm2, (%r15, %rbx, 8)

	# Next i
	addq   $1, %rbx
	jmp    .Louter_loop

.Louter_done:
	# Restore callee-saved registers
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret
	.size mvt, .-mvt
