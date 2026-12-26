	.text
	.globl atax
	.type atax, @function

atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Map arguments to registers
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,  %rbx		# rbx = y
	movq	%r9,  %r10		# r10 = tmp

	# ---------------------------------------------------------
	# Phase 1: tmp = A * x
	# tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	# ---------------------------------------------------------
	movq	$0, %r11		# r11 = i (outer loop counter)

.Lp1_loop_check:
	cmpq	%r12, %r11
	jge	.Lp1_done

	# Calculate row base: A + i * n * 8
	movq	%r11, %rax
	mulq	%r13			# rax = i * n
	shlq	$3, %rax		# rax = i * n * 8
	leaq	(%r14, %rax), %rax	# rax = &A[i*n]

	# Initialize vector accumulator
	vxorpd	%ymm0, %ymm0, %ymm0

	# Initialize scalar remainder accumulator
	vxorpd	%xmm1, %xmm1, %xmm1

	# Pointers for inner loop
	movq	%r15, %rdi		# rdi = x pointer

	# Inner vector loop: n/4 iterations
	movq	%r13, %rcx
	shrq	$2, %rcx		# rcx = n >> 2

.Lp1_vec_chk:
	je	.Lp1_vec_done
	vmovupd	(%rax), %ymm1	# load 4 from A
	vmovupd	(%rdi), %ymm2	# load 4 from x
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax		# next 4 in A
	addq	$32, %rdi		# next 4 in x
	decq	%rcx
	jmp	.Lp1_vec_chk

.Lp1_vec_done:

	# Remainder handling: n % 4 elements
	movq	%r13, %rcx
	andq	$3, %rcx		# rcx = n & 3

.Lp1_rem_chk:
	je	.Lp1_rem_done
	movsd	(%rax), %xmm2
	movsd	(%rdi), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1, %xmm1
	addq	$8, %rax
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lp1_rem_chk

.Lp1_rem_done:

	# Horizontal reduction of ymm0
	# ymm0 = [a, b, c, d]
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0	# xmm0 = [a+c, b+d]
	
	# Sum low and high of xmm0
	# xmm0 = [low, high]
	movhlps	%xmm0, %xmm2		# xmm2 = [high, ...]
	addpd	%xmm2, %xmm0		# xmm0 = [low+high, ...]

	# Add remainder scalar
	addsd	%xmm1, %xmm0		# xmm0 = total sum

	# Store result to tmp[i]
	movq	%r11, %rcx
	shlq	$3, %rcx		# rcx = i * 8
	movsd	%xmm0, (%r10, %rcx)	# tmp[i] = result

	# Increment i and check loop
	incq	%r11
	jmp	.Lp1_loop_check

.Lp1_done:
	# ---------------------------------------------------------
	# Zero out y
	# ---------------------------------------------------------
	movq	%r13, %rcx		# rcx = n
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rax		# rax = y pointer
	shrq	$2, %rcx		# rcx = n / 4

.Lzero_chk:
	je	.Lzero_done
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	decq	%rcx
	jmp	.Lzero_chk

.Lzero_done:

	# Zero remainder
	movq	%r13, %rcx
	andq	$3, %rcx		# rcx = n % 4

.Lzero_rem_chk:
	je	.Lzero_rem_done
	movsd	%xmm0, (%rax)	# store 0.0 (xmm0 is 0 from xorpd? 
				# Wait, vxorpd %ymm0, %ymm0, %ymm0 zeros ymm0.
				# xmm0 is the lower 128 bits, so it is 0.0
	addq	$8, %rax
	decq	%rcx
	jmp	.Lzero_rem_chk

.Lzero_rem_done:

	# ---------------------------------------------------------
	# Phase 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	# Loop over i (rows of A), update y (vectorized over j)
	# ---------------------------------------------------------
	movq	$0, %r11		# r11 = i

.Lp2_loop_check:
	cmpq	%r12, %r11
	jge	.Lp2_done

	# Load tmp[i]
	movq	%r11, %rcx
	shlq	$3, %rcx
	movsd	(%r10, %rcx), %xmm0	# xmm0 = tmp[i]
	
	# Broadcast tmp[i] to ymm
	vbroadcastsd	%xmm0, %ymm1	# ymm1 = [t, t, t, t]

	# Calculate row base
	movq	%r11, %rax
	mulq	%r13			# rax = i * n
	shlq	$3, %rax		# rax = i * n * 8
	leaq	(%r14, %rax), %rax	# rax = &A[i*n]

	# Inner loop over j (columns), step 4
	movq	%r13, %rcx
	shrq	$2, %rcx		# rcx = n >> 2
	movq	%rbx, %rdi		# rdi = y pointer

.Lp2_vec_chk:
	je	.Lp2_vec_done
	vmovupd	(%rax), %ymm2	# load 4 from A row
	vmulpd	%ymm1, %ymm2, %ymm2	# a * t
	vmovupd	(%rdi), %ymm3	# load 4 from y
	vaddpd	%ymm2, %ymm3, %ymm3	# y += a*t
	vmovupd	%ymm3, (%rdi)	# store y
	addq	$32, %rax
	addq	$32, %rdi
	decq	%rcx
	jmp	.Lp2_vec_chk

.Lp2_vec_done:

	# Remainder for Phase 2
	movq	%r13, %rcx
	andq	$3, %rcx		# rcx = n % 4

.Lp2_rem_chk:
	je	.Lp2_rem_done
	movsd	(%rax), %xmm2
	mulsd	%xmm0, %xmm2	# a * t (xmm0 still holds t)
	movsd	(%rdi), %xmm3
	addsd	%xmm2, %xmm3, %xmm3
	movsd	%xmm3, (%rdi)
	addq	$8, %rax
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lp2_rem_chk

.Lp2_rem_done:

	# Increment i
	incq	%r11
	jmp	.Lp2_loop_check

.Lp2_done:
	# ---------------------------------------------------------
	# Epilogue
	# ---------------------------------------------------------
	popl	%r11
	popl	%r10
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size atax, .-atax
