	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

# void heat3d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r8
	pushq   %r9
	pushq   %r10
	pushq   %r11

	movq    %rdi, %r12     # r12 = tsteps
	movq    %rsi, %r13     # r13 = n
	movq    %rdx, %r14     # r14 = A
	movq    %rcx, %r15     # r15 = B

	# Load constants
	movsd   .LC0(%rip), %xmm7   # xmm7 = 0.125

	# Precompute strides in bytes:
	# stride_k = 8
	# stride_j = 8*n
	# stride_i = 8*n*n
	movq    %r13, %r10
	shlq    $3, %r10            # r10 = 8*n (stride_j)
	movq    %r13, %rax
	imulq   %r10, %rax          # rax = 8*n*n (stride_i)
	movq    %rax, %r11          # r11 = stride_i

.L_tsteps:
	testq   %r12, %r12
	jz      .L_end

	# i loop: 1 to n-2
	movq    $1, %r8
.L_i_loop:
	# Check i < n-1
	movq    %r13, %rax
	decq    %rax                 # rax = n-1
	cmpq    %rax, %r8
	jge     .L_next_tstep

	# j loop: 1 to n-2
	movq    $1, %r9
.L_j_loop:
	movq    %r13, %rax
	decq    %rax                 # rax = n-1
	cmpq    %rax, %r9
	jge     .L_next_i

	# k loop: 1 to n-2
	movq    $1, %rbx
.L_k_loop:
	movq    %r13, %rax
	decq    %rax                 # rax = n-1
	cmpq    %rax, %rbx
	jge     .L_next_j

	# Compute linear offset in bytes: idx = (i*n + j)*n + k
	# offset_bytes = idx * 8
	movq    %r8, %rax
	imulq   %r13, %rax           # rax = i*n
	addq    %r9, %rax            # rax = i*n + j
	imulq   %r13, %rax           # rax = (i*n+j)*n
	addq    %rbx, %rax           # rax = (i*n+j)*n + k = idx
	shlq    $3, %rax             # rax = idx * 8 = byte offset

	# Pointers to A and B at this index
	leaq    (%r14, %rax), %rcx   # rcx = &A[i][j][k]
	leaq    (%r15, %rax), %rdi   # rdi = &B[i][j][k]

	# Load A[i][j][k] and its 6 neighbors
	movsd   (%rcx), %xmm0            # xmm0 = A[i][j][k]
	movsd   (%rcx, %r11), %xmm1      # xmm1 = A[i+1][j][k]
	leaq    (%rcx, -%r11), %rsi      # rsi = &A[i-1][j][k]
	movsd   (%rsi), %xmm2            # xmm2 = A[i-1][j][k]
	movsd   (%rcx, %r10), %xmm3      # xmm3 = A[i][j+1][k]
	leaq    (%rcx, -%r10), %rsi      # rsi = &A[i][j-1][k]
	movsd   (%rsi), %xmm4            # xmm4 = A[i][j-1][k]
	movsd   8(%rcx), %xmm5           # xmm5 = A[i][j][k+1]
	movsd   -8(%rcx), %xmm6          # xmm6 = A[i][j][k-1]

	# Compute Laplacian terms:
	# term_i = A[i+1][j][k] + A[i-1][j][k] - 2*A[i][j][k]
	# term_j = A[i][j+1][k] + A[i][j-1][k] - 2*A[i][j][k]
	# term_k = A[i][j][k+1] + A[i][j][k-1] - 2*A[i][j][k]
	# result = A[i][j][k] + 0.125 * (term_i + term_j + term_k)
	#
	# Alternative: result = A[i][j][k] * (1 - 0.375) + 0.125*(sum of 6 neighbors)
	#               = A[i][j][k] * 0.625 + 0.125*(sum of 6 neighbors)
	#
	# Let's compute: sum6 = xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
	# result = 0.625 * xmm0 + 0.125 * sum6
	#
	# Actually, let's just do it directly:
	# result = xmm0 + 0.125*(xmm1 - 2*xmm0 + xmm2 + xmm3 - 2*xmm0 + xmm4 + xmm5 - 2*xmm0 + xmm6)
	#        = xmm0 + 0.125*(xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6 - 6*xmm0)
	#        = xmm0*(1 - 0.75) + 0.125*(xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6)
	#        = 0.25*xmm0 + 0.125*(xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6)

	# sum6 = xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
	movsd   %xmm1, %xmm5           # xmm5 = xmm1
	addsd   %xmm2, %xmm5           # xmm5 = xmm1 + xmm2
	addsd   %xmm3, %xmm5           # xmm5 = xmm1 + xmm2 + xmm3
	addsd   %xmm4, %xmm5           # xmm5 = xmm1 + xmm2 + xmm3 + xmm4
	addsd   %xmm6, %xmm5           # xmm5 = xmm1 + xmm2 + xmm3 + xmm4 + xmm6
	addsd   %xmm5, %xmm5           # Wait, I overwrote xmm5. Let me redo.

	# Redo more carefully:
	movsd   %xmm1, %xmm5           # xmm5 = A[i+1][j][k]
	addsd   %xmm2, %xmm5           # xmm5 = A[i+1] + A[i-1]
	addsd   %xmm3, %xmm5           # xmm5 = A[i+1] + A[i-1] + A[j+1]
	addsd   %xmm4, %xmm5           # xmm5 = A[i+1] + A[i-1] + A[j+1] + A[j-1]
	movsd   %xmm6, %xmm2           # xmm2 = A[k+1] (saved in xmm6 earlier, now move)
	addsd   %xmm5, %xmm2           # Hmm, I need the original xmm5 value plus A[k+1] + A[k-1]
	# This is getting messy. Let me use a cleaner approach.

	# Clean approach:
	# sum6 = (A[i+1] + A[i-1]) + (A[j+1] + A[j-1]) + (A[k+1] + A[k-1])
	# We have: xmm1=A[i+1], xmm2=A[i-1], xmm3=A[j+1], xmm4=A[j-1], xmm5=A[k+1], xmm6=A[k-1]

	movsd   %xmm1, %xmm5           # xmm5 = A[i+1]
	addsd   %xmm2, %xmm5           # xmm5 = A[i+1] + A[i-1]
	movsd   %xmm3, %xmm2           # xmm2 = A[j+1]
	addsd   %xmm4, %xmm2           # xmm2 = A[j+1] + A[j-1]
	addsd   %xmm2, %xmm5           # xmm5 = (A[i+1]+A[i-1]) + (A[j+1]+A[j-1])
	addsd   %xmm6, %xmm5           # xmm5 = ... + A[k-1]  (we lost A[k+1])
	# Wait, I overwrote things. Let me be very careful.

	# Registers at this point:
	# xmm0 = A[i][j][k]
	# xmm1 = A[i+1][j][k]
	# xmm2 = A[i-1][j][k]
	# xmm3 = A[i][j+1][k]
	# xmm4 = A[i][j-1][k]
	# xmm5 = A[i][j][k+1]
	# xmm6 = A[i][j][k-1]
	# xmm7 = 0.125

	# Compute sum6 = xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
	movsd   %xmm1, %xmm2           # xmm2 = xmm1
	addsd   %xmm3, %xmm2           # xmm2 = xmm1 + xmm3
	movsd   %xmm4, %xmm3           # xmm3 = xmm4
	addsd   %xmm5, %xmm3           # xmm3 = xmm4 + xmm5
	addsd   %xmm3, %xmm2           # xmm2 = xmm1 + xmm3 + xmm4 + xmm5
	addsd   %xmm6, %xmm2           # xmm2 = sum of 6 neighbors

	# result = 0.25 * xmm0 + 0.125 * xmm2
	#         = xmm0 * 0.25 + xmm2 * 0.125
	# We have xmm7 = 0.125. 0.25 = 2 * 0.125.
	# result = xmm0 * 2 * 0.125 + xmm2 * 0.125 = (2*xmm0 + xmm2) * 0.125

	movsd   %xmm0, %xmm3           # xmm3 = xmm0
	addsd   %xmm0, %xmm3           # xmm3 = 2*xmm0
	addsd   %xmm2, %xmm3           # xmm3 = 2*xmm0 + xmm2
	mulsd   %xmm7, %xmm3           # xmm3 = 0.125 * (2*xmm0 + xmm2) = result

	# Store to B
	movsd   %xmm3, (%rdi)

	# Now do B -> A swap: compute same expression with A and B swapped
	# Load B[i][j][k] and its 6 neighbors
	movsd   (%rdi), %xmm0            # xmm0 = B[i][j][k]
	movsd   (%rdi, %r11), %xmm1      # xmm1 = B[i+1][j][k]
	leaq    (%rdi, -%r11), %rsi      # rsi = &B[i-1][j][k]
	movsd   (%rsi), %xmm2            # xmm2 = B[i-1][j][k]
	movsd   (%rdi, %r10), %xmm3      # xmm3 = B[i][j+1][k]
	leaq    (%rdi, -%r10), %rsi      # rsi = &B[i][j-1][k]
	movsd   (%rsi), %xmm4            # xmm4 = B[i][j-1][k]
	movsd   8(%rdi), %xmm5           # xmm5 = B[i][j][k+1]
	movsd   -8(%rdi), %xmm6          # xmm6 = B[i][j][k-1]

	# Compute sum6 for B
	movsd   %xmm1, %xmm2           # xmm2 = xmm1
	addsd   %xmm3, %xmm2           # xmm2 = xmm1 + xmm3
	movsd   %xmm4, %xmm3           # xmm3 = xmm4
	addsd   %xmm5, %xmm3           # xmm3 = xmm4 + xmm5
	addsd   %xmm3, %xmm2           # xmm2 = xmm1 + xmm3 + xmm4 + xmm5
	addsd   %xmm6, %xmm2           # xmm2 = sum of 6 neighbors of B

	# result = 0.125 * (2*xmm0 + xmm2)
	movsd   %xmm0, %xmm3           # xmm3 = xmm0
	addsd   %xmm0, %xmm3           # xmm3 = 2*xmm0
	addsd   %xmm2, %xmm3           # xmm3 = 2*xmm0 + xmm2
	mulsd   %xmm7, %xmm3           # xmm3 = result

	# Store to A
	movsd   %xmm3, (%rcx)

	incl    %rbx
	jmp     .L_k_loop

.L_next_j:
	incl    %r9
	jmp     .L_j_loop

.L_next_i:
	incl    %r8
	jmp     .L_i_loop

.L_next_tstep:
	decq    %r12
	jmp     .L_tsteps

.L_end:
	popq    %r11
	popq    %r10
	popq    %r9
	popq    %r8
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .rodata
	.p2align 3
.LC0:
	.double 0.125

	.size heat3d, .-heat3d
