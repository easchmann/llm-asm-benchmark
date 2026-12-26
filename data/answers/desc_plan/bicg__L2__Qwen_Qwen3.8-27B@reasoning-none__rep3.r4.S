	.text
	.globl bicg
	.type bicg, @function

bicg:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10

	# Arguments:
	# %rdi: m
	# %rsi: n
	# %rdx: A
	# %rcx: s
	# %r8:  q
	# %r9:  p
	# Stack: r (at 8*7 + 8 = 64(%rsp) due to prologue pushes)

	movq    64(%rsp), %r15     # r pointer
	movq    %rdi, %r12         # m
	movq    %rsi, %r13         # n

	# We need to zero out s[0..m-1] first.
	# s is in %rcx, m is in %r12.
	# We'll use %rbx as the pointer and %r14 as counter.
	movq    %rcx, %rbx
	movq    %r12, %r14
	testq   %r14, %r14
	je      .Lzero_done
	vxorpd  %xmm0, %xmm0, %xmm0
.Lzero_loop:
	movsd   %xmm0, (%rbx)
	addq    $8, %rbx
	decq    %r14
	jnz     .Lzero_loop
.Lzero_done:

	# Main loop over rows i = 0 to n-1
	movq    $0, %r14           # i = 0
	testq   %r13, %r13
	je      .Lend

.Louter_loop:
	# i is in %r14
	# Calculate A_row pointer: A + i*m*8
	movq    %r14, %r11
	imulq   %r12, %r11         # i*m
	leaq    (%rdx,%r11,8), %r11 # r11 = A_row base

	# Load r[i]
	movsd   (%r15,%r14,8), %xmm0

	# Broadcast r[i] to YMM for s update
	vbroadcastsd %xmm0, %ymm5

	# Initialize accumulator for q[i] dot product
	vxorpd  %ymm1, %ymm1, %ymm1       # acc = 0

	# Inner loop over j (columns)
	# We process 4 doubles at a time if possible.
	# Let's compute how many full AVX iterations.
	movq    %r12, %r10
	shrq    $2, %r10           # count = m / 4

	# Pointers for inner loop
	# A_row is %r11
	# s is %rcx
	# p is %r9
	# Offset/index in %rbx

	movq    $0, %rbx           # j = 0

	testq   %r10, %r10
	je      .Ltail_start

.Linner_loop:
	# Load A_row[j..j+3]
	vmovupd (%r11,%rbx,8), %ymm6

	# Load p[j..j+3]
	vmovupd (%r9,%rbx,8), %ymm7

	# For q[i]: prod = A * p
	vmulpd  %ymm6, %ymm7, %ymm8

	# Accumulate
	vaddpd  %ymm8, %ymm1, %ymm1

	# For s[j]: s += A * r[i]
	vmulpd  %ymm6, %ymm5, %ymm9

	# Load current s[j..j+3]
	vmovupd (%rcx,%rbx,8), %ymm10

	# s_new = s_old + A * r[i]
	vaddpd  %ymm10, %ymm9, %ymm11

	# Store s
	vmovupd %ymm11, (%rcx,%rbx,8)

	# Increment
	addq    $4, %rbx
	decq    %r10
	jnz     .Linner_loop

.Ltail_start:
	# Handle remaining m % 4 elements
	# j is in %rbx, limit is m (%r12)
	cmpq    %r12, %rbx
	je      .Linner_done

.Ltail_loop:
	# Process scalar element j
	movsd   (%r11,%rbx,8), %xmm6  # A[j]
	movsd   (%r9,%rbx,8), %xmm7   # p[j]

	# q contribution
	mulpd   %xmm7, %xmm6          # xmm6 = A[j]*p[j]
	addsd   %xmm6, %xmm1          # acc += product (low 64 bits of ymm1)

	# s contribution
	# A[j] was in xmm6, now multiplied. Need to reload or keep copy?
	# Let's reload A[j] to be safe or just use another register.
	movsd   (%r11,%rbx,8), %xmm8  # A[j]
	mulpd   %xmm0, %xmm8          # xmm8 = A[j] * r[i]
	movsd   (%rcx,%rbx,8), %xmm9  # s[j]
	addpd   %xmm8, %xmm9          # s[j] += ...
	movsd   %xmm9, (%rcx,%rbx,8)  # store

	addq    $1, %rbx
	cmpq    %r12, %rbx
	jb      .Ltail_loop

.Linner_done:
	# Reduce ymm1 (which contains 4 partial sums) to a scalar
	# ymm1[0..3] are sums of A[j]*p[j] for j = k, k+4, ...
	# We need sum of all 4.
	
	# Extract high 128 bits
	vextractf128 $1, %ymm1, %xmm2
	# Add low and high
	vaddpd  %xmm1, %xmm2, %xmm2  # xmm2[0] = sum0+sum2, xmm2[1] = sum1+sum3
	# Horizontal sum of xmm2
	# Use haddpd
	vhaddpd %xmm2, %xmm2, %xmm2  # xmm2[0] = (sum0+sum2) + (sum1+sum3)
	
	# Store q[i]
	movsd   %xmm2, (%r8,%r14,8)

	# Next row
	addq    $1, %r14
	cmpq    %r13, %r14
	jb      .Louter_loop

.Lend:
	vzeroupper
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size bicg, .-bicg
