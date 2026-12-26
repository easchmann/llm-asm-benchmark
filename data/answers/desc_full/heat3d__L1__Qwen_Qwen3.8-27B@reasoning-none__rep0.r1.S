	.section .rodata
	.align 8
.Lc0125:
	.quad	0x3FB999999999999A   # 0.125 (exact)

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

	cmpq    $0, %r12
	jle     .Ldone

.Lstep:
	# ========== PASS 1: B[i][j][k] = A center + 0.125*(laplacian of A) ==========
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
	movsd   (%r13,%r10,8), %xmm1        # center
	leaq    (%r10,%r15), %rax
	movsd   (%r13,%rax,8), %xmm2         # +i
	movq    %r10, %rax
	subq    %r15, %rax
	movsd   (%r13,%rax,8), %xmm3         # -i
	leaq    (%r10,%rbx), %rax
	movsd   (%r13,%rax,8), %xmm4         # +j
	movq    %r10, %rax
	subq    %rbx, %rax
	movsd   (%r13,%rax,8), %xmm5         # -j
	leaq    1(%r10), %rax
	movsd   (%r13,%rax,8), %xmm6         # +k
	leaq    -1(%r10), %rax
	movsd   (%r13,%rax,8), %xmm7         # -k

	# Laplacian: (A[i+1]-2*center+A[i-1]) + (A[j+1]-2*center+A[j-1]) + (A[k+1]-2*center+A[k-1])
	# = (A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]) - 6*center
	addsd   %xmm2, %xmm3                  # xmm3 = A[i+1] + A[i-1]
	addsd   %xmm4, %xmm5                  # xmm5 = A[j+1] + A[j-1]
	addsd   %xmm6, %xmm7                  # xmm7 = A[k+1] + A[k-1]
	addsd   %xmm3, %xmm5                  # xmm5 = sum of 4 face neighbors
	addsd   %xmm7, %xmm5                  # xmm5 = sum of 6 neighbors

	# subtract 6*center
	mulsd   %xmm1, %xmm1                  # xmm1 = center*center (not what we want)
	# Actually let's just do: result = 0.125*(sum6 - 6*center)
	# Let me redo this:
	# We need sum6 - 6*center
	# xmm1 has center. Let's compute 6*center properly.
	# Let's restart the computation part:
	
	# We already have:
	# xmm5 = A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]  (6 neighbors)
	# xmm1 = center
	# We need: 0.125 * (xmm5 - 6*xmm1)
	# Compute 6*center:
	mulsd   %xmm1, %xmm1                  # xmm1 = center^2 - WRONG, need to fix
	# This is getting messy. Let me restructure.
	
	# Let's use a different approach:
	# lap = (A[i+1] - center) + (A[i-1] - center) + (A[j+1] - center) + (A[j-1] - center) + (A[k+1] - center) + (A[k-1] - center)
	# = sum6 - 6*center
	
	# Actually, let me just compute it directly:
	# result = 0.125 * (A[i+1] + A[i-1] + A[j+1] + A[j-1] + A[k+1] + A[k-1] - 6*center)
	
	# I have in xmm5: sum of 6 neighbors
	# I need to subtract 6*center from it.
	
	# Let me load center into a temp and compute 6*center:
	movsd   %xmm1, %xmm3                  # xmm3 = center
	movsd   %xmm1, %xmm4                  # xmm4 = center
	movsd   %xmm1, %xmm5
	# Wait, I overwrote xmm5. Let me be more careful.
	
	# Let me start over with the arithmetic, being careful about register usage.
	# At this point:
	# xmm1 = center
	# xmm2 = A[i+1]
	# xmm3 = A[i-1]  (but we did addsd %xmm2,%xmm3 so xmm3 = A[i+1]+A[i-1])
	# xmm4 = A[j+1]  (but we did addsd %xmm4,%xmm5 so... wait I'm confused)
	
	# Let me trace through more carefully:
	# After loads:
	# xmm1 = center
	# xmm2 = A[i+1]
	# xmm3 = A[i-1]
	# xmm4 = A[j+1]
	# xmm5 = A[j-1]
	# xmm6 = A[k+1]
	# xmm7 = A[k-1]
	
	# After:
	# addsd %xmm2, %xmm3  => xmm3 = A[i-1] + A[i+1]
	# addsd %xmm4, %xmm5  => xmm5 = A[j-1] + A[j+1]
	# addsd %xmm6, %xmm7  => xmm7 = A[k-1] + A[k+1]
	# addsd %xmm3, %xmm5  => xmm5 = A[i-1]+A[i+1]+A[j-1]+A[j+1]
	# addsd %xmm7, %xmm5  => xmm5 = all 6 neighbors sum
	
	# Now xmm5 = sum of 6 neighbors
	# xmm1 = center
	# We need: result = 0.125 * (xmm5 - 6*xmm1)
	
	# Compute 6*center:
	# Let's use xmm6 for this
	movsd   %xmm1, %xmm6                  # xmm6 = center
	addsd   %xmm6, %xmm6                  # xmm6 = 2*center
	movsd   %xmm1, %xmm7                  # xmm7 = center
	addsd   %xmm7, %xmm7                  # xmm7 = 2*center
	addsd   %xmm6, %xmm7                  # xmm7 = 4*center
	movsd   %xmm1, %xmm6                  # xmm6 = center
	addsd   %xmm6, %xmm6                  # xmm6 = 2*center
	addsd   %xmm6, %xmm7                  # xmm7 = 6*center
	
	# Now xmm7 = 6*center
	# Subtract from xmm5
	subsd   %xmm7, %xmm5                  # xmm5 = sum6 - 6*center = laplacian
	
	# Multiply by 0.125
	mulsd   %xmm0, %xmm5                  # xmm5 = 0.125 * laplacian
	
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

	# ========== PASS 2: A[i][j][k] = B center + 0.125*(laplacian of B) ==========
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
	movsd   (%r14,%r10,8), %xmm1        # center
	leaq    (%r10,%r15), %rax
	movsd   (%r14,%rax,8), %xmm2         # +i
	movq    %r10, %rax
	subq    %r15, %rax
	movsd   (%r14,%rax,8), %xmm3         # -i
	leaq    (%r10,%rbx), %rax
	movsd   (%r14,%rax,8), %xmm4         # +j
	movq    %r10, %rax
	subq    %rbx, %rax
	movsd   (%r14,%rax,8), %xmm5         # -j
	leaq    1(%r10), %rax
	movsd   (%r14,%rax,8), %xmm6         # +k
	leaq    -1(%r10), %rax
	movsd   (%r14,%rax,8), %xmm7         # -k

	# Compute laplacian
	addsd   %xmm2, %xmm3
	addsd   %xmm4, %xmm5
	addsd   %xmm6, %xmm7
	addsd   %xmm3, %xmm5
	addsd   %xmm7, %xmm5

	# xmm5 = sum of 6 neighbors, xmm1 = center
	movsd   %xmm1, %xmm6
	addsd   %xmm6, %xmm6
	movsd   %xmm1, %xmm7
	addsd   %xmm7, %xmm7
	addsd   %xmm6, %xmm7
	movsd   %xmm1, %xmm6
	addsd   %xmm6, %xmm6
	addsd   %xmm6, %xmm7
	subsd   %xmm7, %xmm5
	mulsd   %xmm0, %xmm5
	addsd   %xmm1, %xmm5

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
