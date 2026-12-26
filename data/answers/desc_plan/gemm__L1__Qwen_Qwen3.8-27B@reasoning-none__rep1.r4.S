	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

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
	movq %rax, %r11        # r11 = nj * 8 = stride_C (also stride for B rows)

	movq %r12, %rax
	shlq $3, %rax
	# We'll use r10 to hold stride_A but r10 is callee-saved? No, r10 is caller-saved.
	# Let's use a stack slot or a different register.
	# We have rdi, rsi available as scratch (arguments already moved).
	# But in the plan, we used r10 for stride_A. Let's store it on stack or use rdi.
	# Actually, we can just compute stride_A into a register we will overwrite later or keep it.
	# Let's use %r10 for stride_A. It's caller-saved, so it's free to clobber.
	movq %rax, %r10        # r10 = nk * 8 = stride_A

	# Broadcast beta to ymm2
	vbroadcastsd %xmm9, %ymm2

	# Outer loop: i
	movq %rbx, %rax        # i counter (rax)
	movq %r13, %r8         # r8 = C row pointer
	movq %r14, %r9         # r9 = A row pointer

.Louter_test:
	testq %rax, %rax
	je .Lend

.Louter:
	# Phase 1: Scale C[i] by beta
	movq %r8, %rcx         # rcx = current C pointer
	movq %rbp, %rdx        # rdx = nj (j counter)

	cmpq $8, %rdx
	jb .Lscale_rem

.Lscale_vec:
	vmovupd 0(%rcx), %ymm0
	vmulpd %ymm2, %ymm0, %ymm0
	vmovupd %ymm0, 0(%rcx)
	addq $64, %rcx
	subq $8, %rdx
	cmpq $8, %rdx
	jae .Lscale_vec

.Lscale_rem:
	testq %rdx, %rdx
	je .Lafter_scale

.Lscale_rem_loop:
	vmovsd 0(%rcx), %xmm0
	vmulsd %xmm9, %xmm0, %xmm0
	vmovsd %xmm0, 0(%rcx)
	addq $8, %rcx
	decq %rdx
	jne .Lscale_rem_loop

.Lafter_scale:

	# Phase 2: Accumulate over k
	movq %r15, %r16        # r16 = B row pointer
	movq %r12, %rdx        # rdx = nk (k counter)

.Lk_loop:
	testq %rdx, %rdx
	je .Lafter_k

	# Load A[i][k]
	vmovsd 0(%r9), %xmm0
	vmulsd %xmm8, %xmm0, %xmm0   # xmm0 = alpha * A[i][k]
	vbroadcastsd %xmm0, %ymm3    # ymm3 = broadcasted
	vmovsd %xmm0, %xmm4          # xmm4 = scalar copy

	# Accumulate over j
	movq %r8, %r17         # r17 = C[i] pointer
	movq %r16, %r18        # r18 = B[k] pointer
	movq %rbp, %rax        # rax = nj (j counter)

	cmpq $8, %rax
	jb .Lj_rem

.Lj_vec:
	vmovupd 0(%r18), %ymm0
	vmulpd %ymm3, %ymm0, %ymm0
	vmovupd 0(%r17), %ymm1
	vaddpd %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, 0(%r17)
	addq $64, %r17
	addq $64, %r18
	subq $8, %rax
	cmpq $8, %rax
	jae .Lj_vec

.Lj_rem:
	testq %rax, %rax
	je .Lafter_j

.Lj_rem_loop:
	vmovsd 0(%r18), %xmm0
	vmulsd %xmm4, %xmm0, %xmm0
	vmovsd 0(%r17), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, 0(%r17)
	addq $8, %r17
	addq $8, %r18
	decq %rax
	jne .Lj_rem_loop

.Lafter_j:
	# Advance k
	addq $8, %r9           # Next A[i][k+1]
	addq %r11, %r16        # r16 += stride_C (which is stride_B_row)
	decq %rdx
	jne .Lk_loop

.Lafter_k:
	# Advance i
	addq %r11, %r8         # r8 += stride_C
	addq %r10, %r9         # r9 += stride_A
	decq %rax              # i--
	jne .Louter_test

.Lend:
	popl %r11
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbp
	popl %rbx
	ret

	.size gemm, .-gemm
