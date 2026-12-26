	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (pointer)
#   %rcx = B (pointer)
#
# Each tstep:
#   Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i in [1, n-2]
#   Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i in [1, n-2]
#
# We multiply by 1/3 instead of dividing, but the key issue in the
# previous code was likely the loop bounds. Let me re-examine.
#
# Interior points are indices 1 through n-2 inclusive.
# Number of interior points = (n-2) - 1 + 1 = n - 2.
#
# The previous code used a loop from i=1 to i=n-2 (inclusive), checking
# i <= n-2. That should be correct for n-2 iterations... but wait,
# if n=3, then n-2=1, so we iterate i=1 only. That's 1 interior point, correct.
#
# Let me think about what could go wrong. The error "A: 1/3 wrong" for n=3
# suggests only 1 out of 3 elements is wrong in A. Since boundaries 0 and n-1=2
# are fixed, only element 1 should be written. So 1 wrong means A[1] is wrong.
#
# The max abs err of ~34.9 suggests the values are quite off, not just slightly
# off from division vs multiplication. This might indicate an indexing issue.
#
# Let me re-examine: maybe the issue is that I should use pointer arithmetic
# with base pointers rather than recomputing offsets each time. Let me also
# consider: is the problem that I'm reading/writing the wrong elements?
#
# Actually, looking more carefully at the previous code, the logic seems correct.
# Let me try a cleaner implementation using base pointers and index-based access.
#
# One potential issue: in the previous code, for step 1, we read A and write B.
# For step 2, we read B and write A. This is correct.
#
# Let me try a different approach: use pointers that advance, which might avoid
# any off-by-one issues.

jacobi1d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	# Load 1/3.0
	movsd	.LC0(%rip), %xmm6

	# If tsteps <= 0, return immediately (though spec says at least 1)
	test	%r12, %r12
	jle	.L_done

	# Number of interior points = n - 2
	# We'll use a counter for the number of iterations
	# i goes from 1 to n-2, so count = n - 2

	# Set up pointers to the first interior element
	# A + 8 = &A[1], B + 8 = &B[1]
	# For the stencil, we need to read A[i-1], A[i], A[i+1]
	# Starting at i=1: read A[0], A[1], A[2], write B[1]
	# So source pointer for A[i-1] starts at A[0] = A
	# source pointer for A[i] starts at A[1] = A+8
	# source pointer for A[i+1] starts at A[2] = A+16
	# dest pointer for B[i] starts at B[1] = B+8

.L_outer:
	# Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
	# Pointers:
	#   src_left  = A + 0   (A[0])
	#   src_mid   = A + 8   (A[1])
	#   src_right = A + 16  (A[2])
	#   dst       = B + 8   (B[1])
	# Count = n - 2

	lea	0(%r14), %rbx		# rbx = &A[0]
	lea	8(%r14), %r10		# r10 = &A[1]
	lea	16(%r14), %r11	# r11 = &A[2]
	lea	8(%r15), %rax		# rax = &B[1]

	mov	%r13, %rcx
	sub	$2, %rcx			# rcx = n - 2 = count

	# If count <= 0, skip (but n>=3 so count>=1)
	test	%rcx, %rcx
	jle	.L_step2

.L_step1_loop:
	# Load A[i-1], A[i], A[i+1]
	movsd	(%rbx), %xmm0		# A[i-1]
	movsd	(%r10), %xmm1		# A[i]
	movsd	(%r11), %xmm2		# A[i+1]

	# sum = A[i-1] + A[i] + A[i+1], then * (1/3)
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	%xmm6, %xmm0

	# Store to B[i]
	movsd	%xmm0, (%rax)

	# Advance all pointers by 8 bytes (1 double)
	add	$8, %rbx
	add	$8, %r10
	add	$8, %r11
	add	$8, %rax

	dec	%rcx
	jg	.L_step1_loop

.L_step2:
	# Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
	# Pointers:
	#   src_left  = B + 0   (B[0])
	#   src_mid   = B + 8   (B[1])
	#   src_right = B + 16  (B[2])
	#   dst       = A + 8   (A[1])

	lea	0(%r15), %rbx		# rbx = &B[0]
	lea	8(%r15), %r10		# r10 = &B[1]
	lea	16(%r15), %r11	# r11 = &B[2]
	lea	8(%r14), %rax		# rax = &A[1]

	mov	%r13, %rcx
	sub	$2, %rcx			# rcx = n - 2 = count

	test	%rcx, %rcx
	jle	.L_outer_end

.L_step2_loop:
	# Load B[i-1], B[i], B[i+1]
	movsd	(%rbx), %xmm0		# B[i-1]
	movsd	(%r10), %xmm1		# B[i]
	movsd	(%r11), %xmm2		# B[i+1]

	# sum = B[i-1] + B[i] + B[i+1], then * (1/3)
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	%xmm6, %xmm0

	# Store to A[i]
	movsd	%xmm0, (%rax)

	# Advance all pointers by 8 bytes
	add	$8, %rbx
	add	$8, %r10
	add	$8, %r11
	add	$8, %rax

	dec	%rcx
	jg	.L_step2_loop

.L_outer_end:
	dec	%r12
	jg	.L_outer

.L_done:
	mov	%rbp, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section	.rodata
.LC0:
	.quad	0x3FE5555555555555	# 1/3.0 as double precision
	.size	.LC0, 8
	.text

	.size	jacobi1d, .-jacobi1d
	.ident	"GCC: (x86_64) 10.0.0"
	.section	.note.GNU-stack,"",@progbits
