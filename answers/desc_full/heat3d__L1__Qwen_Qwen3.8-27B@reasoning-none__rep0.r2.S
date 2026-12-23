	.section .rodata
	.align 8
.Lc0125:
	.quad	0x3FB999999999999A   # 0.125 (exact)
.Lc6:
	.quad	0x4018000000000000   # 6.0

	.section .text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq   %rbp
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %rbx

	# r12 = tsteps, rbx = n, r13 = A, r14 = B
	movq    %rdi, %r12
	movq    %rsi, %rbx
	movq    %rdx, %r13
	movq    %rcx, %r14

	# r15 = n*n
	movq    %rbx, %r15
	imulq   %rbx, %r15

	# r11 = n - 2 (max interior index)
	leaq    -2(%rbx), %r11

	# Load 0.125
	movsd   .Lc0125(%rip), %xmm0
	# Load 6.0
	movsd   .Lc6(%rip), %xmm8

	cmpq    $0, %r12
	jle     .Ldone

.Lstep:
	# ========== PASS 1: B[i][j][k] = A[i][j][k] + 0.125 * (laplacian of A) ==========
	movq    $1, %rax
.Lp1_i:
	# r8 = i * n * n
	movq    %rax, %r8
	imulq   %rbx, %r8
	imulq   %rbx, %r8

	movq    $1, %rcx
.Lp1_j:
	# r9 = j * n
	movq    %rcx, %r9
	imulq   %rbx, %r9

	movq    $1, %rdx
.Lp1_k:
	# r10 = (i*n + j)*n + k = r8 + r9 + rdx
	leaq    (%r8,%r9), %r10
	addq    %rdx, %r10

	# Load A values
	movsd   (%r13,%r10,8), %xmm1        # center A[i][j][k]
	leaq    (%r10,%r15), %rax
	movsd   (%r13,%rax,8), %xmm2         # A[i+1][j][k]
	movq    %r10, %rax
	subq    %r15, %rax
	movsd   (%r13,%rax,8), %xmm3         # A[i-1][j][k]
	leaq    (%r10,%rbx), %rax
	movsd   (%r13,%rax,8), %xmm4         # A[i][j+1][k]
	movq    %r10, %rax
	subq    %rbx, %rax
	movsd   (%r13,%rax,8), %xmm5         # A[i][j-1][k]
	leaq    1(%r10), %rax
	movsd   (%r13,%rax,8), %xmm6         # A[i][j][k+1]
	leaq    -1(%r10), %rax
	movsd   (%r13,%rax,8), %xmm7         # A[i][j][k-1]

	# Compute laplacian = (A[i+1]-2*center+A[i-1]) + (A[j+1]-2*center+A[j-1]) + (A[k+1]-2*center+A[k-1])
	# = sum of 6 neighbors - 6*center
	addsd   %xmm2, %xmm3                  # xmm3 = A[i+1] + A[i-1]
	addsd   %xmm4, %xmm5                  # xmm5 = A[j+1] + A[j-1]
	addsd   %xmm6, %xmm7                  # xmm7 = A[k+1] + A[k-1]
	addsd   %xmm3, %xmm5                  # xmm5 = sum of 4 face neighbors (i and j directions)
	addsd   %xmm7, %xmm5                  # xmm5 = sum of 6 neighbors

	# Subtract 6*center
	mulsd   %xmm8, %xmm1                  # xmm1 = 6 * center (overwriting center, but we need it later)
	subsd   %xmm1, %xmm5                  # xmm5 = sum6 - 6*center = laplacian

	# Multiply by 0.125
	mulsd   %xmm0, %xmm5                  # xmm5 = 0.125 * laplacian

	# We need to add the original center back. But we overwrote xmm1!
	# Let me reload center.
	movsd   (%r13,%r10,8), %xmm1         # reload center

	# Add center: B = center + 0.125*laplacian
	addsd   %xmm1, %xmm5                  # xmm5 = center + 0.125*laplacian

	# Store to B[r10]
	movsd   %xmm5, (%r14,%r10,8)

	addq    $1, %rdx
	cmpq    %r11, %rdx
	jbe     .Lp1_k

	addq    $1, %rcx
	cmpq    %r11, %rcx
	jbe     .Lp1_j

	addq    $1, %rax
	cmpq    %r11, %rax
	jbe     .Lp1_i

	# ========== PASS 2: A[i][j][k] = B[i][j][k] + 0.125 * (laplacian of B) ==========
	movq    $1, %rax
.Lp2_i:
	movq    %rax, %r8
	imulq   %rbx, %r8
	imulq   %rbx, %r8

	movq    $1, %rcx
.Lp2_j:
	movq    %rcx, %r9
	imulq   %rbx, %r9

	movq    $1, %rdx
.Lp2_k:
	leaq    (%r8,%r9), %r10
	addq    %rdx, %r10

	# Load B values
	movsd   (%r14,%r10,8), %xmm1        # center B[i][j][k]
	leaq    (%r10,%r15), %rax
	movsd   (%r14,%rax,8), %xmm2         # B[i+1][j][k]
	movq    %r10, %rax
	subq    %r15, %rax
	movsd   (%r14,%rax,8), %xmm3         # B[i-1][j][k]
	leaq    (%r10,%rbx), %rax
	movsd   (%r14,%rax,8), %xmm4         # B[i][j+1][k]
	movq    %r10, %rax
	subq    %rbx, %rax
	movsd   (%r14,%rax,8), %xmm5         # B[i][j-1][k]
	leaq    1(%r10), %rax
	movsd   (%r14,%rax,8), %xmm6         # B[i][j][k+1]
	leaq    -1(%r10), %rax
	movsd   (%r14,%rax,8), %xmm7         # B[i][j][k-1]

	# Compute laplacian
	addsd   %xmm2, %xmm3                  # xmm3 = B[i+1] + B[i-1]
	addsd   %xmm4, %xmm5                  # xmm5 = B[j+1] + B[j-1]
	addsd   %xmm6, %xmm7                  # xmm7 = B[k+1] + B[k-1]
	addsd   %xmm3, %xmm5                  # xmm5 = sum of 4 face neighbors
	addsd   %xmm7, %xmm5                  # xmm5 = sum of 6 neighbors

	# Subtract 6*center
	mulsd   %xmm8, %xmm1                  # xmm1 = 6 * center
	subsd   %xmm1, %xmm5                  # xmm5 = laplacian

	# Multiply by 0.125
	mulsd   %xmm0, %xmm5                  # xmm5 = 0.125 * laplacian

	# Reload center
	movsd   (%r14,%r10,8), %xmm1         # reload center

	# Add center
	addsd   %xmm1, %xmm5                  # xmm5 = center + 0.125*laplacian

	# Store to A[r10]
	movsd   %xmm5, (%r13,%r10,8)

	addq    $1, %rdx
	cmpq    %r11, %rdx
	jbe     .Lp2_k

	addq    $1, %rcx
	cmpq    %r11, %rcx
	jbe     .Lp2_j

	addq    $1, %rax
	cmpq    %r11, %rax
	jbe     .Lp2_i

	decq    %r12
	jne     .Lstep

.Ldone:
	popq    %rbx
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	popq    %rbp
	ret

	.size heat3d, .-heat3d
