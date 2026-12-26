	.text
	.globl trmm
	.type trmm, @function
trmm:
	# SysV ABI: rdi=m, rsi=n, xmm0=alpha, rdx=A, r8=B
	# We need:
	#   r12 = m
	#   r13 = n
	#   r14 = A
	#   r15 = B
	#   ymm1 = alpha (broadcast)
	#   rbx = strideA (m*8)
	#   rcx = strideB (n*8)

	# Save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	pushq   %r9
	subq    $16, %rsp

	# Set up registers
	movq    %rdi, %r12              # m
	movq    %rsi, %r13              # n
	movq    %rdx, %r14              # A
	movq    %r8,  %r15              # B

	# alpha in ymm1
	vmovsd  %xmm0, %xmm1
	vbroadcastsd %xmm1, %ymm1

	# Precompute strides in bytes
	movq    %r12, %rax
	salq    $3, %rax                 # m*8
	movq    %rax, %rbx               # strideA
	movq    %r13, %rax
	salq    $3, %rax                 # n*8
	movq    %rax, %rcx               # strideB

	# Outer loop: i = 0 to m-1
	movq    $0, %r9                  # i

.Louter:
	# base_B_i = B + i*n*8
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10       # r10 = &B[i][0]

	# If i == m-1, skip k-loop, go to scale
	cmpq    %r12, %r9
	je      .Lscale

	# k from i+1 to m-1
	movq    %r9, %r8
	addq    $1, %r8                  # r8 = k (starts at i+1)

.Lk_loop:
	# Check if k < m
	cmpq    %r12, %r8
	jge     .Lscale

	# a_ki = A[k*m + i]
	movq    %r8, %rax
	imulq   %r12, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %rax       # rax = &A[k][i]
	movsd   (%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2         # ymm2 = a_ki (broadcast)

	# b_k_ptr = B + k*n*8
	movq    %r8, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r11       # r11 = &B[k][0]

	# j-loop: vectorized over n columns
	movq    %r13, %rax
	andq    $-4, %rax                 # rax = n rounded down to multiple of 4
	cmpq    $0, %rax
	jle     .Lj_tail

	movq    $0, %r11                  # Wait, r11 is b_k_ptr. Let me use rsi for j-loop counter.
	# Actually, I'll use a separate approach. Let me use rsi for j offset in doubles.

	movq    $0, %rsi                  # rsi = j (in doubles, 0 to n-1)
	movq    %rax, %r11                # Wait, r11 was b_k_ptr. I need to save it.

	# I'm making a mess. Let me reorganize register usage for the j-loop.
	# For the j-loop, I need:
	#   r10 = base_B_i
	#   b_k_ptr = &B[k][0]
	#   ymm2 = a_ki
	#   n = r13
	#   Vector count = n & ~3
	#   j counter

	# Let me save b_k_ptr in r8 (we're done with k for this iteration's address calc)
	movq    %r8, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r8         # r8 = &B[k][0]

	# Now r8 = b_k_ptr, r10 = base_B_i, ymm2 = a_ki

	# Vectorized j-loop: process 4 doubles at a time
	movq    %r13, %rax
	andq    $-4, %rax                  # rax = number of full vector iterations * 4 (in doubles)
	cmpq    $0, %rax
	jle     .Lj_tail

	movq    $0, %rsi                   # rsi = j offset in doubles
	movq    %rax, %rcx                 # rcx = end of vector part (in doubles)

.Lvec_loop:
	cmpq    %rcx, %rsi
	jge     .Lvec_done

	# offset = rsi * 8
	movq    %rsi, %rax
	salq    $3, %rax                   # rax = byte offset

	# Load B_i vector
	leaq    (%r10, %rax), %rcx
	vmovupd (%rcx), %ymm0

	# Load B_k vector
	leaq    (%r8, %rax), %rax
	vmovupd (%rax), %ymm3

	# ymm3 *= ymm2
	vmulpd  %ymm2, %ymm3, %ymm3

	# ymm0 += ymm3
	vaddpd  %ymm3, %ymm0, %ymm0

	# Store to B_i
	vmovupd %ymm0, (%rcx)

	addq    $4, %rsi
	jmp     .Lvec_loop

.Lvec_done:
	# Tail: scalar operations for remaining doubles
	movq    %rax, %rsi                 # rsi = start of tail (in doubles)

.Lj_tail:
	cmpq    %r13, %rsi
	jge     .Lk_next

	# Scalar: B[i][j] += a_ki * B[k][j]
	movq    %rsi, %rax
	salq    $3, %rax

	leaq    (%r10, %rax), %rcx         # rcx = &B[i][j]
	leaq    (%r8, %rax), %rax          # rax = &B[k][j]

	movsd   (%rcx), %xmm0
	movsd   (%rax), %xmm3
	mulsd   %xmm2, %xmm3               # xmm3 = B[k][j] * a_ki
	addsd   %xmm3, %xmm0               # xmm0 = B[i][j] + B[k][j]*a_ki
	movsd   %xmm0, (%rcx)

	addq    $1, %rsi
	jmp     .Lj_tail

.Lk_next:
	addq    $1, %r8                   # k++
	cmpq    %r12, %r8
	jb      .Lk_loop

.Lscale:
	# Scale row i by alpha
	# r10 = base_B_i (should still be valid, but let's recompute to be safe)
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10

	# Vectorized scale
	movq    %r13, %rax
	andq    $-4, %rax
	cmpq    $0, %rax
	jle     .Lscale_tail

	movq    $0, %rsi
	movq    %rax, %rcx

.Lscale_vec:
	cmpq    %rcx, %rsi
	jge     .Lscale_done

	movq    %rsi, %rax
	salq    $3, %rax
	leaq    (%r10, %rax), %rcx

	vmovupd (%rcx), %ymm0
	vmulpd  %ymm1, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx)

	addq    $4, %rsi
	jmp     .Lscale_vec

.Lscale_done:
	movq    %rax, %rsi

.Lscale_tail:
	cmpq    %r13, %rsi
	jge     .Louter_next

	movq    %rsi, %rax
	salq    $3, %rax
	leaq    (%r10, %rax), %rcx

	movsd   (%rcx), %xmm0
	mulsd   %xmm1, %xmm0
	movsd   %xmm0, (%rcx)

	addq    $1, %rsi
	jmp     .Lscale_tail

.Louter_next:
	addq    $1, %r9
	cmpq    %r12, %r9
	jb      .Louter

	# Epilogue
	addq    $16, %rsp
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
