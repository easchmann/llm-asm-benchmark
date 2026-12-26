	.text
	.globl heat3d
	.type   heat3d, @function

	.section .rodata
	.align 8
.Lconst_0125:
	.quad 0x3FCA000000000000  # 0.125
.Lconst_025:
	.quad 0x3FCA000000000000  # 0.25 (not actually used, but kept for consistency)

	.text
heat3d:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	pushq   %r9
	pushq   %r8
	pushq   %rbx
	pushq   %rax
	pushq   %rdi
	pushq   %rsi
	pushq   %rdx
	pushq   %rcx

	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	movq    8(%rbp), %r12    # tsteps (adjust offsets after push)
	movq    16(%rbp), %r13   # n
	movq    24(%rbp), %r14   # A
	movq    32(%rbp), %r15   # B

	# Precompute n*n
	movq    %r13, %rax
	imulq   %r13, %rax
	movq    %rax, %rbx         # rbx = n*n

	# Precompute n-2
	leaq    -2(%r13), %r11     # r11 = n-2

	# Main loop over tsteps
	testq   %r12, %r12
	jle     .Ldone

.Louter_loop:
	# First half: A -> B
	movq    %r14, %r9          # r9 = src = A
	movq    %r15, %r10         # r10 = dst = B
	call    .Ldo_pass

	# Second half: B -> A
	movq    %r15, %r9          # r9 = src = B
	movq    %r14, %r10         # r10 = dst = A
	call    .Ldo_pass

	decq    %r12
	jg      .Louter_loop

.Ldone:
	popq    %rcx
	popq    %rdx
	popq    %rsi
	popq    %rdi
	popq    %rax
	popq    %rbx
	popq    %r8
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	ret

.Ldo_pass:
	# r9 = src pointer (base)
	# r10 = dst pointer (base)
	# r13 = n
	# rbx = n*n
	# r11 = n-2

	# Load constant 0.125
	movsd   .Lconst_0125(%rip), %xmm0

	# i goes from 1 to n-2
	movq    $1, %r12

.Lloop_i:
	# j goes from 1 to n-2
	movq    $1, %r14

.Lloop_j:
	# k goes from 1 to n-2
	movq    $1, %rax

.Lloop_k:
	# Compute base offset: i*n^2 + j*n + k
	movq    %r12, %rcx
	imulq   %rbx, %rcx         # rcx = i * n^2
	movq    %r14, %rdx
	imulq   %r13, %rdx         # rdx = j * n
	addq    %rcx, %rdx         # rdx = i*n^2 + j*n
	addq    %rax, %rdx         # rdx = i*n^2 + j*n + k = linear index

	# Source pointer: src + rdx*8
	leaq    (%r9,%rdx,8), %r8  # r8 = &src[i][j][k]
	# Destination pointer: dst + rdx*8
	leaq    (%r10,%rdx,8), %rsi # rsi = &dst[i][j][k]

	# Load center
	movsd   0(%r8), %xmm1      # xmm1 = src[i][j][k]

	# Load neighbors
	# src[i-1][j][k]: index - n^2
	movq    %rdx, %rcx
	subq    %rbx, %rcx
	movsd   (%r9,%rcx,8), %xmm2 # xmm2 = src[i-1][j][k]

	# src[i+1][j][k]: index + n^2
	movq    %rdx, %rcx
	addq    %rbx, %rcx
	movsd   (%r9,%rcx,8), %xmm5 # xmm5 = src[i+1][j][k]

	# src[i][j-1][k]: index - n
	movq    %rdx, %rcx
	subq    %r13, %rcx
	movsd   (%r9,%rcx,8), %xmm6 # xmm6 = src[i][j-1][k]

	# src[i][j+1][k]: index + n
	movq    %rdx, %rcx
	addq    %r13, %rcx
	movsd   (%r9,%rcx,8), %xmm7 # xmm7 = src[i][j+1][k]

	# src[i][j][k-1]: index - 1
	movq    %rdx, %rcx
	subq    $1, %rcx
	movsd   (%r9,%rcx,8), %xmm8 # xmm8 = src[i][j][k-1]

	# src[i][j][k+1]: index + 1
	movq    %rdx, %rcx
	addq    $1, %rcx
	movsd   (%r9,%rcx,8), %xmm9 # xmm9 = src[i][j][k+1]

	# Compute: sum_neighbors = src[i-1][j][k] + src[i+1][j][k] + src[i][j-1][k] + src[i][j+1][k] + src[i][j][k-1] + src[i][j][k+1]
	addsd   %xmm5, %xmm2       # xmm2 = src[i-1] + src[i+1]
	addsd   %xmm7, %xmm6       # xmm6 = src[j-1] + src[j+1]
	addsd   %xmm9, %xmm8       # xmm8 = src[k-1] + src[k+1]
	addsd   %xmm6, %xmm2       # xmm2 = sum of i and j neighbors
	addsd   %xmm8, %xmm2       # xmm2 = sum of all 6 neighbors

	# Compute: result = center + 0.125 * (neighbors - 6*center)
	# = 0.25 * center + 0.125 * neighbors_sum

	# Compute 0.125 * neighbors_sum
	mulsd   %xmm0, %xmm2       # xmm2 = 0.125 * neighbors_sum

	# Compute 0.25 * center
	movsd   %xmm1, %xmm3
	movsd   .Lconst_0125(%rip), %xmm4
	addsd   %xmm4, %xmm4       # xmm4 = 0.25
	mulsd   %xmm1, %xmm4       # xmm4 = 0.25 * center

	# Add
	addsd   %xmm2, %xmm4       # xmm4 = result

	# Store to dst[i][j][k]
	movsd   %xmm4, (%rsi)

	# Increment k
	incq    %rax
	cmpq    %r11, %rax
	jle     .Lloop_k

	# Increment j
	incq    %r14
	cmpq    %r11, %r14
	jle     .Lloop_j

	# Increment i
	incq    %r12
	cmpq    %r11, %r12
	jle     .Lloop_i

	ret

	.size heat3d, .-heat3d
