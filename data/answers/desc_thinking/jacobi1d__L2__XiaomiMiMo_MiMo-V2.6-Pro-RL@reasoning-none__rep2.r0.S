	.text
	.globl jacobi1d
	.p2align 4, 0x90
	.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V ABI args:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Registers used:
#   r12 = i (loop counter for inner loops)
#   r13 = limit for inner loops
#   r14 = tsteps counter
#   r15 = n
#   rax = temp

jacobi1d:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r14        # r14 = tsteps
	movq %rsi, %r15        # r15 = n
	movq %rdx, %rbx        # rbx = A
	movq %rcx, %rbp        # rbp = B

	# Ensure 16-byte stack alignment for potential SSE use
	# (no spills, but good practice)

	movq %r14, %r14        # tsteps counter

	# If tsteps == 0, done (though spec says >= 1)
	testq %r14, %r14
	jle .Ldone

	# Loop over tsteps
.Ltstep_loop:
	# Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, for i = 1 .. n-2
	# Compute the value 0.0 once
	movsd .Ldiv3(%rip), %xmm15  # xmm15 = 1.0/3.0
	# Actually, we can multiply by 1.0/3.0 to avoid a division.

	# Check if we have enough work for vectorization
	# scalar fallback if n < 8
	movq %r15, %rax        # rax = n
	subq $2, %rax          # rax = n - 2
	cmpq $4, %rax          # Need at least 4 interior elements for meaningful vectorization
	jge .Lpass1_vector

	# --- Scalar pass 1 ---
	movq $1, %r12          # i = 1
.Lpass1_scalar_c1:
	cmpq %r15, %r12
	jge .Lpass1_done
	decq %r12              # now r12 = i, but we need to break after n-2
	# Actually, let's rewrite:
	# i goes from 1 to n-2 inclusive.
	# Let's jump to the loop directly.

.Lpass1_scalar:
	movq $1, %r12          # i = 1
.Lpass1_sloop:
	leaq -1(%r15), %rax    # rax = n-1
	cmpq %rax, %r12
	jge .Lpass1_done
	# B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
	movsd -8(%rbx,%r12,8), %xmm0   # A[i-1]
	addsd (%rbx,%r12,8), %xmm0     # + A[i]
	addsd 8(%rbx,%r12,8), %xmm0    # + A[i+1]
	mulsd %xmm15, %xmm0      # * (1/3)
	movsd %xmm0, (%rbp,%r12,8)     # B[i] =...
	incq %r12
	jmp .Lpass1_sloop

.Lpass1_vector:
	movq $1, %r12          # i = 1
	# Compute interior limit: n-2
	leaq -2(%r15), %r13    # r13 = n-2

	# Load 1/3 for AVX2 (4 doubles)
	vbroadcastsd .Ldiv3(%rip), %ymm15  # ymm15 = 1/3.0 (4 copies)

.Lpass1_vloop:
	# Check if we can process 4 elements
	movq %r13, %rax
	subq %r12, %rax
	cmpq $4, %rax
	jl .Lpass1_vector_tail

	# Load A[i-1], A[i], A[i+1] vectors
	# i = r12, base = rbx (A)
	vmovupd -8(%rbx,%r12,8), %ymm0  # A[i-1..i+2]
	vmovupd (%rbx,%r12,8), %ymm1    # A[i..i+3]
	vmovupd 8(%rbx,%r12,8), %ymm2   # A[i+1..i+4]

	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vmulpd %ymm15, %ymm0, %ymm0

	vmovupd %ymm0, (%rbp,%r12,8)

	addq $4, %r12
	jmp .Lpass1_vloop

.Lpass1_vector_tail:
	cmpq %r13, %r12
	jge .Lpass1_done
	movsd -8(%rbx,%r12,8), %xmm0
	addsd (%rbx,%r12,8), %xmm0
	addsd 8(%rbx,%r12,8), %xmm0
	mulsd .Ldiv3(%rip), %xmm0
	movsd %xmm0, (%rbp,%r12,8)
	incq %r12
	jmp .Lpass1_vector_tail

.Lpass1_done:
	# End pass 1

	# Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, for i = 1 .. n-2
	movq %r15, %rax
	subq $2, %rax          # rax = n - 2
	cmpq $4, %rax
	jge .Lpass2_vector

	# --- Scalar pass 2 ---
	movq $1, %r12
.Lpass2_sloop:
	leaq -1(%r15), %rax    # rax = n-1
	cmpq %rax, %r12
	jge .Lpass2_done
	movsd -8(%rbp,%r12,8), %xmm0
	addsd (%rbp,%r12,8), %xmm0
	addsd 8(%rbp,%r12,8), %xmm0
	mulsd %xmm15, %xmm0
	movsd %xmm0, (%rbx,%r12,8)
	incq %r12
	jmp .Lpass2_sloop

.Lpass2_vector:
	movq $1, %r12
	leaq -2(%r15), %r13    # r13 = n-2
	vbroadcastsd .Ldiv3(%rip), %ymm15

.Lpass2_vloop:
	movq %r13, %rax
	subq %r12, %rax
	cmpq $4, %rax
	jl .Lpass2_vector_tail

	vmovupd -8(%rbp,%r12,8), %ymm0
	vmovupd (%rbp,%r12,8), %ymm1
	vmovupd 8(%rbp,%r12,8), %ymm2

	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vmulpd %ymm15, %ymm0, %ymm0

	vmovupd %ymm0, (%rbx,%r12,8)

	addq $4, %r12
	jmp .Lpass2_vloop

.Lpass2_vector_tail:
	cmpq %r13, %r12
	jge .Lpass2_done
	movsd -8(%rbp,%r12,8), %xmm0
	addsd (%rbp,%r12,8), %xmm0
	addsd 8(%rbp,%r12,8), %xmm0
	mulsd .Ldiv3(%rip), %xmm0
	movsd %xmm0, (%rbx,%r12,8)
	incq %r12
	jmp .Lpass2_vector_tail

.Lpass2_done:
	# Decrement tsteps and loop
	decq %r14
	jg .Ltstep_loop

	# Clear upper halves of YMM registers (legacy SSE mixing)
	vzeroupper

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	retq

.size jacobi1d, .-jacobi1d
