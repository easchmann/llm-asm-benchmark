	.text
	.globl heat3d
	.type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

	.section .rodata
	.align 8
Lconst_0125:
	.quad 0.125
Lconst_025:
	.quad 0.25
Lconst_6:
	.quad 6.0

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
	pushq   %rbx
	pushq   %rax

	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	movq    %rdi, %r12      # tsteps
	movq    %rsi, %r13      # n
	movq    %rdx, %r14      # A
	movq    %rcx, %r15      # B

	# Precompute n*n
	movq    %r13, %rax
	imulq   %r13, %rax
	movq    %rax, %rbx      # rbx = n*n

	# Main loop over tsteps
	testq   %r12, %r12
	jle     .Ldone

.Louter_loop:
	# First half: A -> B
	movq    %r14, %r9       # r9 = src = A
	movq    %r15, %r10      # r10 = dst = B
	call    .Ldo_pass

	# Second half: B -> A
	movq    %r15, %r9       # r9 = src = B
	movq    %r14, %r10      # r10 = dst = A
	call    .Ldo_pass

	decq    %r12
	jg      .Louter_loop

.Ldone:
	popq    %rax
	popq    %rbx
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
	# We need to iterate over all interior points (i, j, k) where 1<=i,j,k<=n-2.

	# Load constant 0.125
	movsd   Lconst_0125(%rip), %xmm0
	# Load constant 0.25
	movsd   Lconst_025(%rip), %xmm3
	# Load constant 6.0
	movsd   Lconst_6(%rip), %xmm4

	# Set up loop counters
	# i goes from 1 to n-2
	movq    $1, %r11         # i = 1
	movq    %r13, %rax
	leaq    -2(%rax), %rax   # rax = n-2

.Lloop_i:
	# j goes from 1 to n-2
	movq    $1, %r12         # j = 1 (using r12 which was saved by caller)

.Lloop_j:
	# k goes from 1 to n-2
	movq    $1, %r14         # k = 1 (using r14 which was saved by caller)

	# Compute base offset for i, j: i*n^2 + j*n
	movq    %r11, %rcx
	imulq   %rbx, %rcx    # rcx = i * n^2
	movq    %r12, %rdx
	imulq   %r13, %rdx    # rdx = j * n
	addq    %rcx, %rdx    # rdx = i*n^2 + j*n

.Lloop_k:
	# Current index = rdx + k
	movq    %rdx, %rax
	addq    %r14, %rax    # rax = linear index for (i,j,k)

	# Source pointer: src + rax*8
	leaq    (%r9,%rax,8), %r8   # r8 = &src[i][j][k]
	# Destination pointer: dst + rax*8
	leaq    (%r10,%rax,8), %r11 # r11 = &dst[i][j][k]  (r11 was i counter, but we're in inner loop)

	# Wait, r11 is the i counter. Let me use a different register for dst pointer.
	# Let me use %rsi for dst pointer since it's caller-saved.
	leaq    (%r10,%rax,8), %rsi # rsi = &dst[i][j][k]

	# Load center
	movsd   0(%r8), %xmm1     # xmm1 = src[i][j][k]

	# Load neighbors
	# src[i-1][j][k]: rax - rbx
	movq    %rax, %rcx
	subq    %rbx, %rcx
	movsd   (%r9,%rcx,8), %xmm2  # xmm2 = src[i-1][j][k]

	# src[i+1][j][k]: rax + rbx
	movq    %rax, %rcx
	addq    %rbx, %rcx
	movsd   (%r9,%rcx,8), %xmm5  # xmm5 = src[i+1][j][k]

	# src[i][j-1][k]: rax - r13
	movq    %rax, %rcx
	subq    %r13, %rcx
	movsd   (%r9,%rcx,8), %xmm6  # xmm6 = src[i][j-1][k]

	# src[i][j+1][k]: rax + r13
	movq    %rax, %rcx
	addq    %r13, %rcx
	movsd   (%r9,%rcx,8), %xmm7  # xmm7 = src[i][j+1][k]

	# src[i][j][k-1]: rax - 1
	movq    %rax, %rcx
	subq    $1, %rcx
	movsd   (%r9,%rcx,8), %xmm8  # xmm8 = src[i][j][k-1]

	# src[i][j][k+1]: rax + 1
	movq    %rax, %rcx
	addq    $1, %rcx
	movsd   (%r9,%rcx,8), %xmm9  # xmm9 = src[i][j][k+1]

	# Compute: sum_neighbors = src[i-1][j][k] + src[i+1][j][k] + src[i][j-1][k] + src[i][j+1][k] + src[i][j][k-1] + src[i][j][k+1]
	addsd   %xmm5, %xmm2    # xmm2 = src[i-1] + src[i+1]
	addsd   %xmm7, %xmm6    # xmm6 = src[j-1] + src[j+1]
	addsd   %xmm9, %xmm8    # xmm8 = src[k-1] + src[k+1]
	addsd   %xmm6, %xmm2    # xmm2 = sum of i and j neighbors
	addsd   %xmm8, %xmm2    # xmm2 = sum of all 6 neighbors

	# Compute: result = center + 0.125 * (neighbors - 6*center)
	# = 0.25 * center + 0.125 * neighbors_sum

	# Compute 0.125 * neighbors_sum
	mulsd   %xmm0, %xmm2    # xmm2 = 0.125 * neighbors_sum

	# Compute 0.25 * center
	mulsd   %xmm1, %xmm3    # xmm3 = 0.25 * center

	# Add
	addsd   %xmm2, %xmm3    # xmm3 = result

	# Store to dst[i][j][k]
	movsd   %xmm3, (%rsi)

	# Increment k
	incq    %r14
	movq    %r13, %rax
	leaq    -2(%rax), %rax
	cmpq    %rax, %r14
	jle     .Lloop_k

	# Increment j
	incq    %r12
	movq    %r13, %rax
	leaq    -2(%rax), %rax
	cmpq    %rax, %r12
	jle     .Lloop_j

	# Increment i
	incq    %r11
	cmpq    %rax, %r11
	jle     .Lloop_i

	ret

	.size heat3d, .-heat3d
