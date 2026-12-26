	.text
	.globl heat3d
	.type  heat3d, @function

heat3d:
	push   %rbp
	push   %r15
	push   %r14
	push   %r13
	push   %r12
	push   %rbx
	push   %r11
	push   %r10
	push   %r9
	push   %r8

	# Save arguments
	mov    %rdi, %r15   # r15 = tsteps
	mov    %rsi, %r12   # r12 = n
	mov    %rdx, %r13   # r13 = A
	mov    %rcx, %r14   # r14 = B

	cmp    $3, %r12
	jb     .Learly_return

	# r11 = n - 2 (number of interior points per dimension)
	mov    %r12, %r11
	sub    $2, %r11

	# Precompute byte offsets: n*8 and n*n*8
	lea    (, %r12, 8), %r10   # r10 = n * 8
	mov    %r12, %rax
	imul   %r12, %rax
	lea    (, %rax, 8), %rax   # rax = n * n * 8

	# r8 = t = 0
	xor    %r8, %r8

.Ltime_loop:
	cmp    %r15, %r8
	je     .Ltime_done

	# ============ Phase 1: Update B from A ============
	mov    $1, %r9         # i = 1

.Lphase1_i:
	cmp    %r11, %r9
	ja     .Lphase1_done

	# A_base_i = A + i * (n*n*8)
	mov    %r9, %rax
	imul   %r10, %rax      # rax = i * n * 8 ... wait, r10 = n*8, so i * n*8 = i*n*8
	# Actually we need i * n * n * 8. Let me recompute.
	# r10 = n*8. We need i*n*n*8 = i * (n*n) * 8.
	# Let me recompute: i * n * n * 8
	# rax was i. Let's redo.
	mov    %r9, %rax
	imul   %r12, %rax      # rax = i * n
	imul   %r12, %rax      # rax = i * n * n
	shl    $3, %rax        # rax = i * n * n * 8

	# A_base_i = A + i*n*n*8
	mov    %r13, %rbx
	add    %rax, %rbx      # rbx = A + i*n*n*8

	# B_base_i = B + i*n*n*8
	mov    %r14, %r10
	add    %rax, %r10      # r10 = B + i*n*n*8

	# j loop
	mov    $1, %rcx        # j = 1

.Lphase1_j:
	cmp    %r11, %rcx
	ja     .Lphase1_i_next

	# A_ij_base = A_base_i + j * n * 8  (points to A[i][j][0])
	mov    %rcx, %r8
	imul   %r12, %r8       # r8 = j * n
	shl    $3, %r8         # r8 = j * n * 8

	mov    %rbx, %rdi      # rdi = A[i][j][0]
	add    %r8, %rdi

	# B_ij_base = B_base_i + j * n * 8
	mov    %r10, %rsi      # rsi = B[i][j][0]
	add    %r8, %rsi

	# Now set up pointers for k=1 (we start at k=1, so offset by 8)
	# center_base = A[i][j][1] = rdi + 8
	# We'll work with base at k=0 and offset by 8 for k=1

	# Number of interior k values = n-2 = r11
	# Full vectors of 8: (r11) / 8
	# Remainder: (r11) % 8

	mov    %r11, %rax
	shr    $3, %rax        # rax = (n-2) / 8 = number of full 8-blocks
	mov    %r11, %rcx
	and    $7, %rcx        # rcx = (n-2) % 8 = remainder

	# Set up pointers for k=1
	# rdi  = A[i][j][1]  (center start)
	# rsi  = B[i][j][1]  (dest start)
	# r8   = A[i+1][j][1] = rdi + n*n*8
	# r9   = A[i-1][j][1] = rdi - n*n*8
	# r10  = A[i][j+1][1] = rdi + n*8
	# r11  = A[i][j-1][1] = rdi - n*8
	# rax  = number of vector iterations (recomputed above)

	add    $8, %rdi        # rdi -> A[i][j][1]
	add    $8, %rsi        # rsi -> B[i][j][1]

	# Compute neighbor base pointers (at k=1)
	mov    %rdi, %r8
	add    $0, %r8         # placeholder
	# r8 = A[i+1][j][1] = A[i][j][1] + n*n*8
	# We need n*n*8. Let me compute it.
	mov    %r12, %rbx
	imul   %r12, %rbx
	shl    $3, %rbx        # rbx = n*n*8

	mov    %rdi, %r8
	add    %rbx, %r8       # r8 = A[i+1][j][1]

	mov    %rdi, %r9
	sub    %rbx, %r9       # r9 = A[i-1][j][1]

	mov    %rdi, %r10
	lea    (, %r12, 8), %rbx  # rbx = n*8
	add    %rbx, %r10      # r10 = A[i][j+1][1]

	mov    %rdi, %r11
	sub    %rbx, %r11      # r11 = A[i][j-1][1]

	# Now rax = number of vector blocks, rcx = remainder
	# rdi = center ptr (A[i][j][1])
	# rsi = dest ptr   (B[i][j][1])
	# r8  = i+1 ptr
	# r9  = i-1 ptr
	# r10 = j+1 ptr
	# r11 = j-1 ptr

	# Vector loop
.Lphase1_vec:
	jecxz  .Lphase1_scalar  # if rax == 0, skip to scalar
	# Wait, rax is the counter. Let me use a different register.
	# Actually, I'll use a decrement loop.
	# Let me use %r15 as the vector counter? No, r15 = tsteps.
	# Let me use a local variable on stack or just loop with rax.

	# I'll use a simple loop: while rax > 0
	jbe    .Lphase1_scalar  # if rax <= 0, skip

.Lphase1_vec_body:
	# Load 8 doubles from each source
	vmovupd (%rdi), %ymm0   # center
	vmovupd (%r8),  %ymm1   # i+1
	vmovupd (%r9),  %ymm2   # i-1
	vmovupd (%r10), %ymm3   # j+1
	vmovupd (%r11), %ymm4   # j-1

	# k-1: load from rdi - 8
	vmovupd -8(%rdi), %ymm5   # k-1

	# k+1: load from rdi + 8
	vmovupd 8(%rdi), %ymm6    # k+1

	# Sum neighbors: ymm1 + ymm2 + ymm3 + ymm4 + ymm5 + ymm6
	vaddpd %ymm2, %ymm1, %ymm1   # ymm1 = i+1 + i-1
	vaddpd %ymm3, %ymm1, %ymm1   # ymm1 += j+1
	vaddpd %ymm4, %ymm1, %ymm1   # ymm1 += j-1
	vaddpd %ymm5, %ymm1, %ymm1   # ymm1 += k-1
	vaddpd %ymm6, %ymm1, %ymm1   # ymm1 += k+1

	# result = 0.125 * (neisum + 2.0 * center)
	# First: 2.0 * center
	vmulpd %ymm0, %ymm0, %ymm2   # ymm2 = 2*center
	vaddpd %ymm1, %ymm2, %ymm2   # ymm2 = neisum + 2*center

	# Multiply by 0.125
	# 0.125 = 1/8, so we can use vdivpd or just multiply
	# Use a constant: 0x3F10000000000000
	mov    $0x3F10000000000000, %rax
	movq   %rax, %xmm7
	vmovddup %xmm7, %ymm7         # ymm7 = 0.125
	vmulpd %ymm7, %ymm2, %ymm2   # ymm2 = 0.125 * (neisum + 2*center)

	# Store to B
	vmovupd %ymm2, (%rsi)

	# Advance pointers by 64 bytes
	lea    64(%rdi), %rdi
	lea    64(%rsi), %rsi
	lea    64(%r8),  %r8
	lea    64(%r9),  %r9
	lea    64(%r10), %r10
	lea    64(%r11), %r11

	dec    %rax
	jne    .Lphase1_vec_body

	# Scalar remainder
.Lphase1_scalar:
	jecxz  .Lphase1_j_next   # if rcx == 0, done with k-loop
	mov    %rcx, %rax        # rax = remaining k values

.Lphase1_scalar_body:
	# Scalar computation for one k value
	movsd  (%rdi), %xmm0     # center
	movsd  (%r8),  %xmm1     # i+1
	movsd  (%r9),  %xmm2     # i-1
	movsd  (%r10), %xmm3     # j+1
	movsd  (%r11), %xmm4     # j-1
	movsd  -8(%rdi), %xmm5   # k-1
	movsd  8(%rdi), %xmm6    # k+1

	# Sum neighbors
	addsd  %xmm2, %xmm1      # i+1 + i-1
	addsd  %xmm3, %xmm1      # + j+1
	addsd  %xmm4, %xmm1      # + j-1
	addsd  %xmm5, %xmm1      # + k-1
	addsd  %xmm6, %xmm1      # + k+1

	# 2.0 * center
	mov    $0x4000000000000000, %rax
	movq   %rax, %xmm7
	mulsd  %xmm0, %xmm7      # xmm7 = 2.0 * center

	# neisum + 2*center
	addsd  %xmm7, %xmm1      # xmm1 = neisum + 2*center

	# Multiply by 0.125
	mov    $0x3F10000000000000, %rax
	movq   %rax, %xmm7
	mulsd  %xmm1, %xmm7      # xmm7 = 0.125 * (neisum + 2*center)

	# Store
	movsd  %xmm7, (%rsi)

	# Advance by 8 bytes
	lea    8(%rdi), %rdi
	lea    8(%rsi), %rsi
	lea    8(%r8),  %r8
	lea    8(%r9),  %r9
	lea    8(%r10), %r10
	lea    8(%r11), %r11

	dec    %rax
	jne    .Lphase1_scalar_body

.Lphase1_j_next:
	inc    %rcx
	jmp    .Lphase1_j

.Lphase1_i_next:
	inc    %r9
	jmp    .Lphase1_i

.Lphase1_done:
	# ============ Phase 2: Update A from B ============
	mov    $1, %r9         # i = 1

.Lphase2_i:
	cmp    %r11, %r9
	ja     .Lphase2_done

	# A_base_i = A + i * n*n*8
	mov    %r9, %rax
	imul   %r12, %rax
	imul   %r12, %rax
	shl    $3, %rax

	# For phase 2, source is B, dest is A
	# B_base_i = B + i*n*n*8  (source base)
	# A_base_i = A + i*n*n*8  (dest base)

	mov    %r14, %rbx
	add    %rax, %rbx      # rbx = B + i*n*n*8 (source slice)

	mov    %r13, %r10
	add    %rax, %r10      # r10 = A + i*n*n*8 (dest slice)

	mov    $1, %rcx        # j = 1

.Lphase2_j:
	cmp    %r11, %rcx
	ja     .Lphase2_i_next

	mov    %rcx, %r8
	imul   %r12, %r8
	shl    $3, %r8

	# Source: B[i][j][0]
	mov    %rbx, %rdi
	add    %r8, %rdi       # rdi = B[i][j][0]

	# Dest: A[i][j][0]
	mov    %r10, %rsi
	add    %r8, %rsi       # rsi = A[i][j][0]

	# Advance to k=1
	add    $8, %rdi
	add    $8, %rsi

	# Recompute neighbor offsets (same as before)
	mov    %r12, %rbx
	imul   %r12, %rbx
	shl    $3, %rbx        # rbx = n*n*8

	mov    %rdi, %r8
	add    %rbx, %r8       # r8 = B[i+1][j][1]

	mov    %rdi, %r9
	sub    %rbx, %r9       # r9 = B[i-1][j][1]

	mov    %rdi, %r10
	lea    (, %r12, 8), %rbx
	add    %rbx, %r10      # r10 = B[i][j+1][1]

	mov    %rdi, %r11
	sub    %rbx, %r11      # r11 = B[i][j-1][1]

	# Number of vectors and remainder
	mov    %r11, %rax
	# Wait, r11 is now a pointer! I need n-2 for the count.
	# I lost the n-2 count. Let me recompute.
	mov    %r12, %rax
	sub    $2, %rax
	shr    $3, %rax        # rax = (n-2)/8
	mov    %r12, %rcx
	sub    $2, %rcx
	and    $7, %rcx        # rcx = (n-2)%8

.Lphase2_vec:
	jbe    .Lphase2_scalar

.Lphase2_vec_body:
	vmovupd (%rdi), %ymm0   # center (from B)
	vmovupd (%r8),  %ymm1   # i+1
	vmovupd (%r9),  %ymm2   # i-1
	vmovupd (%r10), %ymm3   # j+1
	vmovupd (%r11), %ymm4   # j-1
	vmovupd -8(%rdi), %ymm5  # k-1
	vmovupd 8(%rdi), %ymm6   # k+1

	vaddpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm4, %ymm1, %ymm1
	vaddpd %ymm5, %ymm1, %ymm1
	vaddpd %ymm6, %ymm1, %ymm1

	vmulpd %ymm0, %ymm0, %ymm2
	vaddpd %ymm1, %ymm2, %ymm2

	mov    $0x3F10000000000000, %rax
	movq   %rax, %xmm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm7, %ymm2, %ymm2

	vmovupd %ymm2, (%rsi)

	lea    64(%rdi), %rdi
	lea    64(%rsi), %rsi
	lea    64(%r8),  %r8
	lea    64(%r9),  %r9
	lea    64(%r10), %r10
	lea    64(%r11), %r11

	dec    %rax
	jne    .Lphase2_vec_body

.Lphase2_scalar:
	jecxz  .Lphase2_j_next
	mov    %rcx, %rax

.Lphase2_scalar_body:
	movsd  (%rdi), %xmm0
	movsd  (%r8),  %xmm1
	movsd  (%r9),  %xmm2
	movsd  (%r10), %xmm3
	movsd  (%r11), %xmm4
	movsd  -8(%rdi), %xmm5
	movsd  8(%rdi), %xmm6

	addsd  %xmm2, %xmm1
	addsd  %xmm3, %xmm1
	addsd  %xmm4, %xmm1
	addsd  %xmm5, %xmm1
	addsd  %xmm6, %xmm1

	mov    $0x4000000000000000, %rax
	movq   %rax, %xmm7
	mulsd  %xmm0, %xmm7

	addsd  %xmm7, %xmm1

	mov    $0x3F10000000000000, %rax
	movq   %rax, %xmm7
	mulsd  %xmm1, %xmm7

	movsd  %xmm7, (%rsi)

	lea    8(%rdi), %rdi
	lea    8(%rsi), %rsi
	lea    8(%r8),  %r8
	lea    8(%r9),  %r9
	lea    8(%r10), %r10
	lea    8(%r11), %r11

	dec    %rax
	jne    .Lphase2_scalar_body

.Lphase2_j_next:
	inc    %rcx
	jmp    .Lphase2_j

.Lphase2_i_next:
	inc    %r9
	jmp    .Lphase2_i

.Lphase2_done:
	inc    %r8
	jmp    .Ltime_loop

.Ltime_done:
	jmp    .Lepilogue

.Learly_return:
	mov    %r15, %rdi

.Lepilogue:
	pop    %r8
	pop    %r9
	pop    %r10
	pop    %r11
	pop    %rbx
	pop    %r12
	pop    %r13
	pop    %r14
	pop    %r15
	pop    %rbp
	ret

	.size heat3d, .-heat3d
