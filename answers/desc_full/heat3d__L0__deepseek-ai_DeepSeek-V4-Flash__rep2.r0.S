	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# We'll use:
	#   r8  = n
	#   r9  = n^2 (for indexing)
	#   r10 = n^3 (total elements)
	#   r11 = row/plane stride

	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp          # align stack

	movq %rsi, %r8         # n
	imulq %r8, %r9         # r9 = n*n
	movq %r9, %r10
	imulq %r8, %r10        # r10 = n^3
	movq $8, %r11
	imulq %r9, %r11        # r11 = 8*n*n (bytes per plane)

	# We'll keep i/j/k loop counters:
	# r12 = inner k index, r13 = j index, r14 = i index, r15 = i*plane_size

	# Load constants
	movsd .Lc125(%rip), %xmm14   # 0.125
	movsd .Lc2(%rip), %xmm15     # 2.0

	# tsteps loop
	movq %rdi, %rax
	movq %rax, %rbx             # save tsteps

.Lt_loop:
	testq %rbx, %rbx
	jz .Ldone

	# --- first B update (from A) ---
	movq $1, %r14               # i = 1
.Li_loop1:
	cmpq %r8, %r14
	jge .Lend_i1

	# compute base offset for i in B and A
	# B index: ((i)*n + j)*n + k
	# use r15 as offset i*n^2
	movq %r14, %r15
	imulq %r9, %r15             # i*n^2
	addq $1, %r13               # j = 1 (but careful since r13 used later)
	xorq %r13, %r13
	incq %r13                   # r13 = j = 1
.Lj_loop1:
	cmpq %r8, %r13
	jge .Lend_j1

	# k loop
	movq $1, %r12
.Lk_loop1:
	cmpq %r8, %r12
	jge .Lend_k1

	# compute addresses
	# A[i+1][j][k] etc. We'll do a 7-point stencil efficiently.
	# addresses:
	# baseA = rdx + ( (i*n^2) + (j*n) + k )*8
	# similarly for B.

	leaq (%rdx,%r15,8), %rax      # A + 8*i*n^2
	leaq (%rcx,%r15,8), %r10      # B + 8*i*n^2

	# j offset
	movq %r13, %r11
	imulq %r8, %r11               # j*n
	leaq (%rax,%r11,8), %rax      # A + i*n^2 + j*n
	leaq (%r10,%r11,8), %r10      # B + ...

	# k offset
	leaq (%rax,%r12,8), %rax
	leaq (%r10,%r12,8), %r10

	# Now rax points to A[i][j][k], r10 to B[i][j][k]
	# Load A[i][j][k] and neighbors

	movsd (%rax), %xmm0          # A[i][j][k]
	# i+1
	movsd 8*%r9(%rax), %xmm1     # A[i+1][j][k]  (offset + n^2 doubles)
	movsd -8*%r9(%rax), %xmm2    # A[i-1][j][k]
	# j+1
	movsd 8*%r8(%rax), %xmm3     # A[i][j+1][k]
	movsd -8*%r8(%rax), %xmm4    # A[i][j-1][k]
	# k+1
	movsd 8(%rax), %xmm5         # A[i][j][k+1]
	movsd -8(%rax), %xmm6        # A[i][j][k-1]

	# compute B = 0.125*( sum of (neighbors - 2*center) ) + center
	# We'll accumulate in xmm7
	xorpd %xmm7, %xmm7
	subsd %xmm0, %xmm1
	subsd %xmm0, %xmm2
	subsd %xmm0, %xmm3
	subsd %xmm0, %xmm4
	subsd %xmm0, %xmm5
	subsd %xmm0, %xmm6
	addsd %xmm1, %xmm7
	addsd %xmm2, %xmm7
	addsd %xmm3, %xmm7
	addsd %xmm4, %xmm7
	addsd %xmm5, %xmm7
	addsd %xmm6, %xmm7
	mulsd %xmm14, %xmm7          # *0.125
	addsd %xmm0, %xmm7           # + A[i][j][k]
	movsd %xmm7, (%r10)          # B[i][j][k] = ...

	incq %r12
	jmp .Lk_loop1
.Lend_k1:
	incq %r13
	jmp .Lj_loop1
.Lend_j1:
	incq %r14
	jmp .Li_loop1
.Lend_i1:

	# --- second A update (from B) ---
	# Same loops, but swap A and B
	movq $1, %r14
.Li_loop2:
	cmpq %r8, %r14
	jge .Lend_i2

	movq %r14, %r15
	imulq %r9, %r15
	movq $1, %r13
.Lj_loop2:
	cmpq %r8, %r13
	jge .Lend_j2

	movq $1, %r12
.Lk_loop2:
	cmpq %r8, %r12
	jge .Lend_k2

	leaq (%rcx,%r15,8), %rax      # B + i*n^2
	leaq (%rdx,%r15,8), %r10      # A + i*n^2
	movq %r13, %r11
	imulq %r8, %r11
	addq %r11, %rax
	addq %r11, %r10
	addq %r12, %rax
	addq %r12, %r10

	movsd (%rax), %xmm0          # B[i][j][k]
	movsd 8*%r9(%rax), %xmm1
	movsd -8*%r9(%rax), %xmm2
	movsd 8*%r8(%rax), %xmm3
	movsd -8*%r8(%rax), %xmm4
	movsd 8(%rax), %xmm5
	movsd -8(%rax), %xmm6

	xorpd %xmm7, %xmm7
	subsd %xmm0, %xmm1
	subsd %xmm0, %xmm2
	subsd %xmm0, %xmm3
	subsd %xmm0, %xmm4
	subsd %xmm0, %xmm5
	subsd %xmm0, %xmm6
	addsd %xmm1, %xmm7
	addsd %xmm2, %xmm7
	addsd %xmm3, %xmm7
	addsd %xmm4, %xmm7
	addsd %xmm5, %xmm7
	addsd %xmm6, %xmm7
	mulsd %xmm14, %xmm7
	addsd %xmm0, %xmm7
	movsd %xmm7, (%r10)          # A[i][j][k] = ...

	incq %r12
	jmp .Lk_loop2
.Lend_k2:
	incq %r13
	jmp .Lj_loop2
.Lend_j2:
	incq %r14
	jmp .Li_loop2
.Lend_i2:

	decq %rbx
	jmp .Lt_loop

.Ldone:
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.section .rodata
.Lc125: .double 0.125
.Lc2:   .double 2.0
	.size heat3d, .-heat3d
