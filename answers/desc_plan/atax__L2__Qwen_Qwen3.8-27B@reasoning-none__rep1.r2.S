	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments (System V AMD64):
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double*)
	# %rcx = x (const double*)
	# %r8  = y (double*)
	# %r9  = tmp (double*)

	# Prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments to callee-saved / working registers
	movq %rdi, %rbx      # rbx = m
	movq %rsi, %r12      # r12 = n
	movq %rdx, %r13      # r13 = A
	movq %rcx, %r14      # r14 = x
	movq %r8,  %r15      # r15 = y
	movq %r9,  %r10      # r10 = tmp (caller-saved, but we use it throughout)

	# =========================================================
	# Step 1: tmp = A * x
	# For each row i of A: tmp[i] = dot(A[i, :], x)
	# =========================================================

	# i = 0
	movq $0, %r11        # r11 = i (row index)

.Lstep1_loop:
	cmpq %rbx, %r11
	jge .Lstep1_done

	# Compute pointer to A[i, 0] = A + i * n * 8
	movq %r11, %rax
	imulq %r12, %rax     # rax = i * n
	shlq $3, %rax        # rax = i * n * 8
	addq %r13, %rax      # rax = A + i*n*8
	movq %rax, %r9       # r9 = pointer to A[i, 0]

	# Pointer to x
	movq %r14, %r8       # r8 = pointer to x

	# Initialize accumulator ymm0 to 0
	vxorpd %ymm0, %ymm0, %ymm0

	# Vectorized dot product loop: process 4 doubles at a time
	movq %r12, %rax
	shrq $2, %rax        # rax = n / 4

	# If n < 4, skip the vector loop
	cmpq $0, %rax
	je .Lstep1_vec_done

.Lstep1_vec_loop:
	# Load 4 doubles from A row
	vmovupd (%r9), %ymm1
	# Load 4 doubles from x
	vmovupd (%r8), %ymm2
	# Multiply
	vmulpd %ymm1, %ymm2, %ymm3
	# Accumulate
	vaddpd %ymm3, %ymm0, %ymm0
	# Advance pointers
	addq $32, %r9
	addq $32, %r8
	# Decrement counter
	decq %rax
	jnz .Lstep1_vec_loop

.Lstep1_vec_done:
	# Handle remainder: 0 to 3 elements
	movq %r12, %rax
	andq $3, %rax        # rax = n % 4

.Lstep1_rem_loop:
	je .Lstep1_rem_done
	# Load scalar
	vmovsd (%r9), %xmm1
	vmovsd (%r8), %xmm2
	vmulpd %xmm1, %xmm2, %xmm3
	vaddpd %xmm3, %xmm0, %xmm0
	# Advance
	addq $8, %r9
	addq $8, %r8
	decq %rax
	jmp .Lstep1_rem_loop
.Lstep1_rem_done:

	# Reduce ymm0 to scalar
	# ymm0 = [e0, e1, e2, e3]
	# Extract low 128: xmm1 = [e0, e1]
	# Extract high 128: xmm2 = [e2, e3]
	vextracti128 $0, %ymm0, %xmm1
	vextracti128 $1, %ymm0, %xmm2
	# Horizontal add for xmm1: e0 + e1
	vshufpd $0x01, %xmm1, %xmm4   # xmm4 = [e1, e0, e1, e0]
	vaddpd %xmm1, %xmm4, %xmm1    # xmm1[0] = e0+e1, xmm1[1] = e1+e0
	# Horizontal add for xmm2: e2 + e3
	vshufpd $0x01, %xmm2, %xmm5   # xmm5 = [e3, e2, e3, e2]
	vaddpd %xmm2, %xmm5, %xmm2    # xmm2[0] = e2+e3, xmm2[1] = e3+e2
	# Add the two results
	vaddpd %xmm1, %xmm2, %xmm1    # xmm1[0] = e0+e1+e2+e3

	# Store to tmp[i]
	movq %r11, %rax
	shlq $3, %rax
	addq %r10, %rax     # rax = tmp + i*8
	vmovsd %xmm1, (%rax)

	# Increment i
	incl %r11
	jmp .Lstep1_loop

.Lstep1_done:

	# =========================================================
	# Step 2: y = A^T * tmp
	# First, zero out y[0..n-1]
	# =========================================================
	movq %r15, %r8       # r8 = pointer to y (current position)
	movq %r12, %rax
	shrq $2, %rax        # rax = n / 4

	# Zero vector
	vxorpd %ymm0, %ymm0, %ymm0

.Lzero_vec_loop:
	cmpq $0, %rax
	je .Lzero_vec_done
	vmovupd %ymm0, (%r8)
	addq $32, %r8
	decq %rax
	jmp .Lzero_vec_loop

.Lzero_vec_done:
	# Zero remainder
	movq %r12, %rax
	andq $3, %rax
.Lzero_rem_loop:
	je .Lzero_rem_done
	vxorpd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%r8)
	addq $8, %r8
	decq %rax
	jmp .Lzero_rem_loop
.Lzero_rem_done:

	# Now, for each row i of A:
	#   ti = tmp[i]
	#   for j = 0..n-1:
	#       y[j] += A[i,j] * ti

	movq $0, %r11        # r11 = i

.Lstep2_loop:
	cmpq %rbx, %r11
	jge .Lstep2_done

	# Load ti = tmp[i]
	movq %r11, %rax
	shlq $3, %rax
	addq %r10, %rax      # rax = tmp + i*8
	vmovsd (%rax), %xmm1
	vbroadcastsd %xmm1, %ymm1   # ymm1 = ti broadcast

	# Pointer to A[i, 0]
	movq %r11, %rax
	imulq %r12, %rax     # rax = i * n
	shlq $3, %rax
	addq %r13, %rax      # rax = A + i*n*8
	movq %rax, %rdx      # rdx = pointer to A[i, 0]

	# Pointer to y
	movq %r15, %r8       # r8 = pointer to y

	# Inner loop over j: y[j] += A[i,j] * ti
	movq %r12, %rax
	shrq $2, %rax        # rax = n / 4

.Lstep2_vec_loop:
	cmpq $0, %rax
	je .Lstep2_vec_done
	# Load 4 doubles from A
	vmovupd (%rdx), %ymm2
	# Multiply by ti
	vmulpd %ymm1, %ymm2, %ymm3
	# Load 4 doubles from y
	vmovupd (%r8), %ymm4
	# Add
	vaddpd %ymm3, %ymm4, %ymm5
	# Store to y
	vmovupd %ymm5, (%r8)
	# Advance
	addq $32, %rdx
	addq $32, %r8
	decq %rax
	jmp .Lstep2_vec_loop

.Lstep2_vec_done:
	# Handle remainder
	movq %r12, %rax
	andq $3, %rax
.Lstep2_rem_loop:
	je .Lstep2_rem_done
	# Load scalar from A
	vmovsd (%rdx), %xmm2
	# Multiply by ti
	vmulsd %xmm1, %xmm2, %xmm3
	# Load scalar from y
	vmovsd (%r8), %xmm4
	# Add
	vaddsd %xmm3, %xmm4, %xmm5
	# Store to y
	vmovsd %xmm5, (%r8)
	# Advance
	addq $8, %rdx
	addq $8, %r8
	decq %rax
	jmp .Lstep2_rem_loop
.Lstep2_rem_done:

	# Increment i
	incl %r11
	jmp .Lstep2_loop

.Lstep2_done:

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size atax, .-atax
