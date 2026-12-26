	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

heat3d:
	# System V x86-64 calling convention:
	#   %rdi = tsteps
	#   %rsi = n
	#   %rdx = A (double *)
	#   %rcx = B (double *)

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Assign arguments to callee-saved registers for stability
	movq    %rdi, %r12          # tsteps
	movq    %rsi, %r13          # n
	movq    %rdx, %r14          # A
	movq    %rcx, %r15          # B

	# Precompute n*n for stride offsets
	movq    %r13, %rbx
	imulq   %r13, %rbx          # %rbx = n*n

	# Load constants
	movsd   $.125, %xmm0        # 0.125
	movsd   $.25,  %xmm1        # 0.25

	# Outer time-step loop
.Louter:
	cmpq    $0, %r12
	jle     .Ldone

	# -------------------------------------------------------
	# First half-step: B[i,j,k] = update(A)
	# -------------------------------------------------------
	movq    $1, %r10            # i = 1
.Li1:
	cmpq    %r13, %r10
	jge     .Lsecond_pass       # i goes from 1 to n-2

	movq    $1, %r11            # j = 1
.Lj1:
	cmpq    %r13, %r11
	jge     .Li1_next

	movq    $1, %r9             # k = 1
.Lk1:
	cmpq    %r13, %r9
	jge     .Lj1_next

	# Compute linear index: idx = i*n*n + j*n + k
	movq    %r10, %rax
	imulq   %rbx, %rax          # rax = i * n*n
	movq    %r11, %rdi
	imulq   %r13, %rdi          # rdi = j * n
	addq    %rdi, %rax          # rax = i*n*n + j*n
	addq    %r9, %rax           # rax = idx

	# Load 6 neighbors and center from A (r14)
	# center: A[i,j,k]
	movsd   (%r14,%rax,1), %xmm3

	# A[i+1,j,k]: offset +n*n
	lea     %rax,%rdi
	addq    %rbx, %rdi
	movsd   (%r14,%rdi,1), %xmm4

	# A[i-1,j,k]: offset -n*n
	lea     %rax,%rdi
	subq    %rbx, %rdi
	movsd   (%r14,%rdi,1), %xmm5

	# A[i,j+1,k]: offset +n
	lea     %rax,%rdi
	addq    %r13, %rdi
	movsd   (%r14,%rdi,1), %xmm6

	# A[i,j-1,k]: offset -n
	lea     %rax,%rdi
	subq    %r13, %rdi
	movsd   (%r14,%rdi,1), %xmm7

	# A[i,j,k+1]: offset +1
	lea     %rax,%rdi
	addq    $1, %rdi
	movsd   (%r14,%rdi,1), %xmm8

	# A[i,j,k-1]: offset -1
	lea     %rax,%rdi
	subq    $1, %rdi
	movsd   (%r14,%rdi,1), %xmm9

	# Sum of 6 neighbors
	addsd   %xmm4, %xmm5                     # (i+1) + (i-1)
	addsd   %xmm6, %xmm7                     # (j+1) + (j-1)
	addsd   %xmm8, %xmm9                     # (k+1) + (k-1)
	addsd   %xmm5, %xmm7                     # pair_i + pair_j
	addsd   %xmm7, %xmm9                     # total sum of 6 neighbors

	# result = 0.125 * sum + 0.25 * center
	mulsd   %xmm0, %xmm9                     # 0.125 * sum
	mulsd   %xmm3, %xmm1                     # 0.25 * center
	addsd   %xmm9, %xmm1                     # final result

	# Store to B[i,j,k]
	movsd   %xmm1, (%r15,%rax,1)

	addq    $1, %r9
	jmp     .Lk1

.Lj1_next:
	addq    $1, %r11
	jmp     .Lj1

.Li1_next:
	addq    $1, %r10
	jmp     .Li1

.Lsecond_pass:
	# -------------------------------------------------------
	# Second half-step: A[i,j,k] = update(B)
	# -------------------------------------------------------
	movq    $1, %r10            # i = 1
.Li2:
	cmpq    %r13, %r10
	jge     .Louter_next

	movq    $1, %r11            # j = 1
.Lj2:
	cmpq    %r13, %r11
	jge     .Li2_next

	movq    $1, %r9             # k = 1
.Lk2:
	cmpq    %r13, %r9
	jge     .Lj2_next

	# Compute linear index: idx = i*n*n + j*n + k
	movq    %r10, %rax
	imulq   %rbx, %rax          # rax = i * n*n
	movq    %r11, %rdi
	imulq   %r13, %rdi          # rdi = j * n
	addq    %rdi, %rax          # rax = i*n*n + j*n
	addq    %r9, %rax           # rax = idx

	# Load 6 neighbors and center from B (r15)
	# center: B[i,j,k]
	movsd   (%r15,%rax,1), %xmm3

	# B[i+1,j,k]: offset +n*n
	lea     %rax,%rdi
	addq    %rbx, %rdi
	movsd   (%r15,%rdi,1), %xmm4

	# B[i-1,j,k]: offset -n*n
	lea     %rax,%rdi
	subq    %rbx, %rdi
	movsd   (%r15,%rdi,1), %xmm5

	# B[i,j+1,k]: offset +n
	lea     %rax,%rdi
	addq    %r13, %rdi
	movsd   (%r15,%rdi,1), %xmm6

	# B[i,j-1,k]: offset -n
	lea     %rax,%rdi
	subq    %r13, %rdi
	movsd   (%r15,%rdi,1), %xmm7

	# B[i,j,k+1]: offset +1
	lea     %rax,%rdi
	addq    $1, %rdi
	movsd   (%r15,%rdi,1), %xmm8

	# B[i,j,k-1]: offset -1
	lea     %rax,%rdi
	subq    $1, %rdi
	movsd   (%r15,%rdi,1), %xmm9

	# Sum of 6 neighbors
	addsd   %xmm4, %xmm5                     # (i+1) + (i-1)
	addsd   %xmm6, %xmm7                     # (j+1) + (j-1)
	addsd   %xmm8, %xmm9                     # (k+1) + (k-1)
	addsd   %xmm5, %xmm7                     # pair_i + pair_j
	addsd   %xmm7, %xmm9                     # total sum of 6 neighbors

	# result = 0.125 * sum + 0.25 * center
	mulsd   %xmm0, %xmm9                     # 0.125 * sum
	mulsd   %xmm3, %xmm1                     # 0.25 * center
	addsd   %xmm9, %xmm1                     # final result

	# Store to A[i,j,k]
	movsd   %xmm1, (%r14,%rax,1)

	addq    $1, %r9
	jmp     .Lk2

.Lj2_next:
	addq    $1, %r11
	jmp     .Lj2

.Li2_next:
	addq    $1, %r10
	jmp     .Li2

.Louter_next:
	decq    %r12
	jmp     .Louter

.Ldone:
	# Restore callee-saved registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size heat3d, .-heat3d
