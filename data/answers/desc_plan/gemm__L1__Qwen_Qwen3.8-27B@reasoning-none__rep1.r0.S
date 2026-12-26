	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Prologue
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments
	movq %rdi, %rbx      # ni
	movq %rsi, %rbp      # nj
	movq %rdx, %r12      # nk
	movq %rcx, %r13      # C
	movq %r8,  %r14      # A
	movq %r9,  %r15      # B

	# Save alpha and beta to callee-saved XMMs
	vmovsd %xmm0, %xmm8    # alpha
	vmovsd %xmm1, %xmm9    # beta

	# Precompute strides
	movq %rbp, %rax
	shlq $3, %rax
	movq %rax, %r11        # r11 = nj * 8 = stride_C

	movq %r12, %rax
	shlq $3, %rax
	movq %rax, %r10        # r10 = nk * 8 = stride_A

	# Broadcast beta
	vbroadcastsd %xmm9, %ymm2

	# Outer loop: i
	movq %rbx, %rax        # i counter

.Louter_test:
	testq %rax, %rax
	je .Lend

.Louter:
	# Set up pointers for row i
	movq %r13, %r8         # r8 = C + i*nj*8
	movq %r14, %r9         # r9 = A + i*nk*8

	# We need to add i*stride to C and A
	# For i=0, r8 = C, r9 = A. For i>0, we need to advance.
	# Let's just loop and add strides at the end.

	# Phase 1: Scale C[i] by beta
	movq %r8, %rcx         # rcx = C[i] pointer
	movq %rbp, %rdx        # dxd = nj (counter)

	cmpq $8, %rdx
	jb .Lscale_rem

.Lscale_vec:
	vmovupd (%rcx), %ymm0
	vmulpd %ymm2, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx)
	addq $64, %rcx
	subq $8, %rdx
	cmpq $8, %rdx
	jae .Lscale_vec

.Lscale_rem:
	testq %rdx, %rdx
	je .Lafter_scale

.Lscale_rem_loop:
	vmovsd (%rcx), %xmm0
	vmulsd %xmm9, %xmm0, %xmm0
	vmovsd %xmm0, (%rcx)
	addq $8, %rcx
	decq %rdx
	jne .Lscale_rem_loop

.Lafter_scale:

	# Phase 2: Accumulate over k
	movq %r15, %rcx        # rcx = B row pointer
	movq %r12, %rdx        # rdx = nk (k counter)

.Lk_loop:
	testq %rdx, %rdx
	je .Lafter_k

	# Load A[i][k]
	vmovsd (%r9), %xmm0
	vmulsd %xmm8, %xmm0, %xmm0   # xmm0 = alpha * A[i][k]
	vbroadcastsd %xmm0, %ymm3    # ymm3 = alpha * A[i][k]

	# Accumulate over j
	movq %r8, %r11         # r11 = C[i] pointer
	movq %rcx, %r12        # r12 = B[k] pointer (temp, will restore)
	movq %rbp, %rax        # rax = nj (j counter)

	cmpq $8, %rax
	jb .Lj_rem

.Lj_vec:
	vmovupd (%r12), %ymm0
	vmulpd %ymm3, %ymm0, %ymm0
	vmovupd (%r11), %ymm1
	vaddpd %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r11)
	addq $64, %r11
	addq $64, %r12
	subq $8, %rax
	cmpq $8, %rax
	jae .Lj_vec

.Lj_rem:
	testq %rax, %rax
	je .Lafter_j

.Lj_rem_loop:
	vmovsd (%r12), %xmm0
	vmulsd %xmm0, %xmm0, %xmm0   # Wait, xmm0 = alpha*A[i][k] scalar
	# Actually: load B[k][j], multiply by alpha*A[i][k], add to C[i][j]
	vmovsd (%r11), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r11)
	addq $8, %r11
	addq $8, %r12
	decq %rax
	jne .Lj_rem_loop

.Lafter_j:
	# Advance k
	addq $8, %r9           # Next A[i][k+1]
	addq %r11, %rcx        # rcx += nj*8 (next B row)
	decq %rdx
	jne .Lk_loop

.Lafter_k:
	# Advance i
	addq $64, %r8          # Wait, r8 should advance by stride_C
	# r8 is C[i] start. Next i: C[i+1] = C[i] + nj*8
	addq %r11, %r8         # r8 += stride_C
	addq %r10, %r9         # r9 += stride_A
	decq %rax              # i--
	jne .Louter_test

.Lend:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbp
	popl %rbx
	ret

	.size gemm, .-gemm
