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

	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	movq %rsp, %rbp
	subq $16, %rsp  # align to 32 bytes (AVX-friendly)

	# Save input pointers and sizes to callee-saved / available registers
	movq %rdi, %r10      # r10 = ni
	movq %rsi, %r11      # r11 = nj
	movq %rdx, %r15      # r15 = nk
	movq %rcx, %r12      # r12 = C
	movq %r8,  %r13      # r13 = A
	movq %r9,  %r14      # r14 = B

	# Broadcast alpha and beta into YMM registers
	vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (all 8 lanes)
	vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  (all 8 lanes)

	# Compute strides (in bytes)
	# stride_C = stride_B = nj * 8
	movq %r11, %r9
	shlq $3, %r9          # r9 = nj * 8
	# stride_A = nk * 8
	movq %r15, %r8
	shlq $3, %r8          # r8 = nk * 8

	# Main loop over rows i = 0 .. ni-1
	movq $0, %r10        # i = 0  (we'll use r10 as both the loop counter and index; but we already set r10=ni above)
	# Let's restructure: use r10 as loop counter for i
	movq %r15, %rax      # save nk temporarily? No, r15 is nk.
	# Actually, let me reassign:
	# Use r10 = i (row index, starts at 0)
	# We'll decrement ni from a saved copy
	movq %rdi, %rax      # rax = ni (loop bound)

	movq $0, %r10        # i = 0
.Louter_loop:
	cmpq %rax, %r10
	jge .Ldone           # if i >= ni, exit

	# ---- Beta phase: C[i][j] *= beta for j = 0..nj-1 ----
	# ptr_C_row = C + i * (nj*8)
	movq %r12, %r11b     # not a valid register; let's use %rbx for ptr_C_row
	# Compute ptr_C_row = C + i * stride_C
	movq %r10, %rax
	imulq %r9, %rax      # rax = i * (nj*8)
	leaq (%r12, %rax), %rbx   # rbx = &C[i][0]

	# Apply beta to the row
	movq %r15, %rcx      # rcx = nj (number of elements to process)
	movq %rbx, %rdx     # rdx = ptr_C_row
	vmovupd %ymm1, %ymm2  # ymm2 = beta
.Lbeta_vec:
	cmpq $8, %rcx
	jl .Lbeta_tail
	# Process 8 doubles at a time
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

	# ---- K loop: for k = 0..nk-1 ----
	# ptr_A_row = A + i * (nk*8)
	movq %r10, %rax
	imulq %r8, %rax      # rax = i * (nk*8)
	leaq (%r13, %rax), %rbx   # rbx = &A[i][0]

	movq $0, %rcx       # k = 0
	movq %r15, %rdx     # rdx = nk (bound for k loop)
.Lk_loop:
	cmpq %rdx, %rcx
	jge .Lk_done        # if k >= nk, exit

	# Load A[i][k] and compute alpha * A[i][k]
	# A[i][k] is at rbx + k*8
	movq %rcx, %rax
	shlq $3, %rax
	leaq (%rbx, %rax), %rax   # rax = &A[i][k]
	vmovsd (%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2
	vmulpd %ymm0, %ymm2, %ymm2  # ymm2 = alpha * A[i][k]

	# ptr_B_row = B + k * (nj*8)
	movq %rcx, %rax
	imulq %r9, %rax      # rax = k * (nj*8)
	leaq (%r14, %rax), %rax   # rax = &B[k][0]

	# ptr_C_row is still at rbx from beta phase? No, rbx was reused.
	# Recompute ptr_C_row = C + i * (nj*8)
	movq %r10, %rcx
	imulq %r9, %rcx      # rcx = i * (nj*8)
	leaq (%r12, %rcx), %rcx   # rcx = &C[i][0]

	# J loop: for j = 0..nj-1, C[i][j] += (alpha*A[i][k]) * B[k][j]
	movq %r15, %rdx     # rdx = nj (bound for j loop) — wait, r15 is nk. We need nj.
	# Actually, nj is in the original %rsi, but we saved it? Let me check.
	# We moved %rsi to %r11 earlier. So nj is in %r11.
	movq %r11, %rdx     # rdx = nj

	movq %rax, %rax     # rax already holds &B[k][0]
	movq %rcx, %rcx     # rcx already holds &C[i][0]
	# Use %r8 as j counter
	movq $0, %r8
.Lj_loop:
	cmpq %rdx, %r8
	jge .Lj_done

	# Vector part: process 8 doubles if possible
	movq %r8, %rax
	# remaining = nj - j
	subq %r8, %rdx
	movq %rdx, %rax     # rax = remaining j elements
	cmpq $8, %rax
	jl .Lj_tail

	# Process 8 doubles
	.Lj_vec_body:
		# rax points to B[k][j], rcx points to C[i][j]
		vmovupd (%rax), %ymm3
		vmulpd %ymm2, %ymm3, %ymm3
		vaddpd (%rcx), %ymm3, %ymm3
		vmovupd %ymm3, (%rcx)
		addq $64, %rax
		addq $64, %rcx
		addq $8, %r8
		subq $8, %rdx
		cmpq $8, %rdx
		jge .Lj_vec_body
		jmp .Lj_done

.Lj_tail:
	# Process remaining j elements scalar
.Lj_tail_body:
		cmpq $0, %rdx
		je .Lj_done
		vmovsd (%rax), %xmm3
		vmulsd %xmm2, %xmm3, %xmm3
		vaddsd (%rcx), %xmm3, %xmm3
		vmovsd %xmm3, (%rcx)
		addq $8, %rax
		addq $8, %rcx
		addq $1, %r8
		subq $1, %rdx
		jnz .Lj_tail_body
.Lj_done:

	# Increment k
	addq $1, %rcx
	jmp .Lk_loop

.Lk_done:
	# Increment i
	addq $1, %r10
	jmp .Louter_loop

.Ldone:
	# Restore registers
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
