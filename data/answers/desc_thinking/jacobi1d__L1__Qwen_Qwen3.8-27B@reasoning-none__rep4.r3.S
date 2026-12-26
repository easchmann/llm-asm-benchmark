	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align 4

# void jacobi1d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

jacobi1d:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdx, %r12      # r12 = A
	movq    %rcx, %r13      # r13 = B
	movq    %rsi, %r14      # r14 = n
	movq    %rdi, %r15      # r15 = tsteps

	# rbx = n - 2 (number of interior points)
	movq    %r14, %rbx
	subq    $2, %rbx

	# Set up 1/3 constant in xmm0 and ymm0
	# 1.0/3.0 = 0x3FD5555555555555
	movabs  $0x3FD5555555555555, %rax
	movq    %rax, %xmm0
	vbroadcastsd %xmm0, %ymm0   # ymm0 = [1/3, 1/3, ...]

	# Outer loop: tsteps times
.Louter:
	testq   %r15, %r15
	jle     .Lend

	# ===== First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 =====
	# We process interior indices 1 through n-2.
	# In vector form, we process 8 consecutive output indices at a time.
	# For output indices starting at idx (which is i, the index in B),
	# we need A[idx-1], A[idx], A[idx+1] for each of those indices.
	#
	# Let's re-index: we want to compute B[j] for j = 1, 2, ..., n-2.
	# We'll use a counter 'done' that tracks how many of the interior
	# points have been computed. The next interior index to compute is 'done + 1'.
	#
	# For a vector of 8 outputs starting at interior index base+1 (where base = done),
	# we need A[base], A[base+1], ..., A[base+8]
	# and store to B[base+1], ..., B[base+8]

	movq    $0, %r10        # r10 = base (number of interior points done so far)
	movq    %rbx, %r11      # r11 = remaining interior points

.Lfirst_vec:
	cmpq    $8, %r11
	jl      .Lfirst_scalar

	# We are going to compute B[r10+1 .. r10+8]
	# We need A[r10 .. r10+8] (9 doubles)
	# Load A[r10 .. r10+7] into ymm1 (8 doubles)
	# Load A[r10+8] into a separate location, or handle the alignment differently.

	# Actually, let's load three aligned ymm registers:
	# left:  A + 8*r10       -> A[r10 .. r10+7]
	# mid:   A + 8*(r10+1)   -> A[r10+1 .. r10+8]
	# right: A + 8*(r10+2)   -> A[r10+2 .. r10+9]  -- PROBLEM: r10+9 may be out of bounds!

	# The issue: for the last 8 elements, we might need A[n-1] which is valid,
	# but if we're doing 8 elements ending at n-2, the rightmost access would be A[n-1],
	# which is fine. But if r10+2+7 = r10+9 >= n, we're reading past the array.
	#
	# Wait: r11 >= 8 means we have at least 8 interior points left.
	# Interior points are 1 to n-2, so there are n-2 of them.
	# If r11 >= 8, then r10 + 8 <= r10 + (n-2 - r10) = n-2.
	# So the largest interior index we compute is r10+8 <= n-2.
	# We need A[r10+8+1] = A[r10+9] for the right neighbor of the last element.
	# r10+9 <= (n-2-8) + 9 = n-1. So A[n-1] is the boundary, which is valid!
	# 
	# So the maximum index we access is A[n-1], which is within bounds.

	leaq    (%r12,%r10,8), %rax       # &A[r10]
	leaq    8(%rax), %r9              # &A[r10+1]
	leaq    16(%rax), %r8             # &A[r10+2]

	vmovapd (%rax), %ymm1
	vmovapd (%r9), %ymm2
	vmovapd (%r8), %ymm3

	vaddpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm3, %ymm1, %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1

	# Store to B[r10+1 .. r10+8]
	leaq    8(%r13,%r10,8), %rax
	vmovapd %ymm1, (%rax)

	addq    $8, %r10
	subq    $8, %r11
	jmp     .Lfirst_vec

.Lfirst_scalar:
	testq   %r11, %r11
	jz      .Lfirst_done

.Lfirst_scalar_loop:
	# For index = r10 + 1:
	# B[r10+1] = (A[r10] + A[r10+1] + A[r10+2]) / 3
	leaq    (%r12,%r10,8), %rax       # &A[r10]
	leaq    8(%r13,%r10,8), %r9       # &B[r10+1]

	vmovsd  (%rax), %xmm1
	vaddsd  8(%rax), %xmm1, %xmm1
	vaddsd  16(%rax), %xmm1, %xmm1

	vmulpd  %xmm0, %xmm1, %xmm1

	vmovsd  %xmm1, (%r9)

	addq    $1, %r10
	decq    %r11
	jnz     .Lfirst_scalar_loop

.Lfirst_done:

	# ===== Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 =====
	movq    $0, %r10
	movq    %rbx, %r11

.Lsecond_vec:
	cmpq    $8, %r11
	jl      .Lsecond_scalar

	# We are going to compute A[r10+1 .. r10+8]
	# We need B[r10 .. r10+8] (9 doubles)
	# Maximum index: r10+9 <= n-1, which is valid.

	leaq    (%r13,%r10,8), %rax
	leaq    8(%rax), %r9
	leaq    16(%rax), %r8

	vmovapd (%rax), %ymm1
	vmovapd (%r9), %ymm2
	vmovapd (%r8), %ymm3

	vaddpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm3, %ymm1, %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1

	# Store to A[r10+1 .. r10+8]
	leaq    8(%r12,%r10,8), %rax
	vmovapd %ymm1, (%rax)

	addq    $8, %r10
	subq    $8, %r11
	jmp     .Lsecond_vec

.Lsecond_scalar:
	testq   %r11, %r11
	jz      .Lsecond_done

.Lsecond_scalar_loop:
	# For index = r10 + 1:
	# A[r10+1] = (B[r10] + B[r10+1] + B[r10+2]) / 3
	leaq    (%r13,%r10,8), %rax
	leaq    8(%r12,%r10,8), %r9       # &A[r10+1]

	vmovsd  (%rax), %xmm1
	vaddsd  8(%rax), %xmm1, %xmm1
	vaddsd  16(%rax), %xmm1, %xmm1

	vmulpd  %xmm0, %xmm1, %xmm1

	vmovsd  %xmm1, (%r9)

	addq    $1, %r10
	decq    %r11
	jnz     .Lsecond_scalar_loop

.Lsecond_done:

	decq    %r15
	jmp     .Louter

.Lend:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size jacobi1d, .-jacobi1d
