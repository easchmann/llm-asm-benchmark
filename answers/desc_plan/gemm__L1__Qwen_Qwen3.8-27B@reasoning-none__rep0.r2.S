	.text
	.globl gemm
	.type gemm, @function

gemm:
	# System V AMD64 calling convention:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rcx = C
	# %r8  = A
	# %r9  = B

	# Prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	# Align stack to 16 bytes if necessary (already aligned due to pushes, but ensure 16-byte boundary for AVX)
	# 6 pushes = 48 bytes + push rbp = 8 bytes = 56 bytes. 56 is divisible by 8, not 16.
	# Add 16 bytes to ensure 16-byte alignment for any future needs or strict AVX alignment.
	subq $16, %rsp

	# Save arguments to callee-saved registers
	movq %rdi, %r10   # r10 = ni
	movq %rsi, %r11   # r11 = nj
	movq %rdx, %r15   # r15 = nk
	movq %rcx, %r12   # r12 = C
	movq %r8,  %r13   # r13 = A
	movq %r9,  %r14   # r14 = B

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha
	vbroadcastsd %xmm1, %ymm1  # ymm1 = beta

	# Compute strides (bytes)
	movq %r11, %r9    # r9 = nj
	shlq $3, %r9      # r9 = nj * 8 (stride for C and B rows)
	movq %r15, %r8    # r8 = nk
	shlq $3, %r8      # r8 = nk * 8 (stride for A rows)

	# Outer loop: for i = 0; i < ni; i++
	movq $0, %rax     # rax = i counter
	movq %r10, %rcx   # rcx = ni (bound for i loop)

.Louter_loop:
	cmpq %rcx, %rax
	jge .Ldone        # if i >= ni, exit

	# --- Beta phase: C[i][*] *= beta ---
	# Compute pointer to C[i][0]
	movq %rax, %rdx
	imulq %r9, %rdx   # rdx = i * (nj * 8)
	leaq (%r12, %rdx), %rbx  # rbx = &C[i][0]

	# Apply beta to the row of length nj
	movq %r11, %rcx   # rcx = nj (remaining count)
	movq %rbx, %rdx   # rdx = current pointer in C row

.Lbeta_vec:
	cmpq $8, %rcx
	jl .Lbeta_tail

.Lbeta_vec_body:
	vmovupd (%rdx), %ymm3
	vmulpd %ymm1, %ymm3, %ymm3
	vmovupd %ymm3, (%rdx)
	addq $64, %rdx
	subq $8, %rcx
	cmpq $8, %rcx
	jge .Lbeta_vec_body
	jmp .Lbeta_done

.Lbeta_tail:
	cmpq $0, %rcx
	je .Lbeta_done

.Lbeta_tail_body:
	vmovsd (%rdx), %xmm3
	vmulsd %xmm1, %xmm3, %xmm3
	vmovsd %xmm3, (%rdx)
	addq $8, %rdx
	subq $1, %rcx
	jnz .Lbeta_tail_body

.Lbeta_done:

	# --- K loop: for k = 0; k < nk; k++ ---
	# Compute pointer to A[i][0]
	movq %rax, %rdx
	imulq %r8, %rdx   # rdx = i * (nk * 8)
	leaq (%r13, %rdx), %rdx  # rdx = &A[i][0]

	movq $0, %r8      # r8 = k counter
	movq %r15, %r9    # r9 = nk (bound for k loop)

.Lk_loop:
	cmpq %r9, %r8
	jge .Lk_done      # if k >= nk, exit

	# Load A[i][k]
	# A[i][k] is at A[i][0] + k * 8
	movq %r8, %rcx
	shlq $3, %rcx     # rcx = k * 8
	leaq (%rdx, %rcx), %rcx  # rcx = &A[i][k]
	vmovsd (%rcx), %xmm2
	vbroadcastsd %xmm2, %ymm2  # ymm2 = A[i][k]
	vmulpd %ymm0, %ymm2, %ymm2 # ymm2 = alpha * A[i][k]

	# Compute pointer to B[k][0]
	movq %r8, %rcx
	imulq %r11, %rcx  # rcx = k * nj
	shlq $3, %rcx     # rcx = k * nj * 8
	leaq (%r14, %rcx), %rcx  # rcx = &B[k][0]

	# Compute pointer to C[i][0] (again, for the inner loop)
	movq %rax, %rdx
	imulq %r11, %rdx  # rdx = i * nj
	shlq $3, %rdx     # rdx = i * nj * 8
	leaq (%r12, %rdx), %rdx  # rdx = &C[i][0]

	# --- J loop: for j = 0; j < nj; j++ ---
	# We process C[i][j] += ymm2 * B[k][j]
	# Use %r10 as j counter? No, r10 is ni.
	# Use %r11? No, r11 is nj.
	# Let's use %rax as j counter? No, rax is i.
	# We need a scratch register. Let's use %r10 (ni) temporarily? No, we need ni later? No, ni is in rcx for the outer loop.
	# Actually, rcx holds ni for the outer loop. We can use r10 for the j counter.
	# But wait, r10 was used for ni. We saved it.
	# Let's use %r10 for the j counter and %r11 for the nj bound (which we have).
	
	movq $0, %r10     # r10 = j counter
	movq %r11, %r9    # r9 = nj (bound for j loop)

.Lj_loop:
	cmpq %r9, %r10
	jge .Lj_done      # if j >= nj, exit

	# Vector part: process 8 doubles
	movq %r9, %rax    # rax = remaining j
	subq %r10, %rax
	cmpq $8, %rax
	jl .Lj_tail

.Lj_vec_body:
	# C[i][j..j+7] += ymm2 * B[k][j..j+7]
	vmovupd (%rcx), %ymm3       # Load B[k][j..j+7]
	vmulpd %ymm2, %ymm3, %ymm3  # ymm3 = ymm2 * B[k][j..j+7]
	vaddpd (%rdx), %ymm3, %ymm3 # ymm3 = C[i][j..j+7] + ymm3
	vmovupd %ymm3, (%rdx)       # Store back to C[i][j..j+7]
	addq $64, %rcx              # Advance B pointer
	addq $64, %rdx              # Advance C pointer
	addq $8, %r10               # Advance j
	subq $8, %rax
	cmpq $8, %rax
	jge .Lj_vec_body
	jmp .Lj_done

.Lj_tail:
	cmpq $0, %rax
	je .Lj_done

.Lj_tail_body:
	vmovsd (%rcx), %xmm3        # Load B[k][j]
	vmulsd %xmm2, %xmm3, %xmm3  # xmm3 = ymm2 * B[k][j]
	vaddsd (%rdx), %xmm3, %xmm3 # xmm3 = C[i][j] + xmm3
	vmovsd %xmm3, (%rdx)        # Store back to C[i][j]
	addq $8, %rcx
	addq $8, %rdx
	addq $1, %r10
	subq $1, %rax
	jnz .Lj_tail_body

.Lj_done:

	# Increment k
	addq $1, %r8
	jmp .Lk_loop

.Lk_done:

	# Increment i
	addq $1, %rax
	jmp .Louter_loop

.Ldone:
	vzeroupper
	addq $16, %rsp
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gemm, .-gemm
