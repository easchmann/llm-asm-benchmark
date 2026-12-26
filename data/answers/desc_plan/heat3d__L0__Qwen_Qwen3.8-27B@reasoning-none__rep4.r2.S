	.text
	.globl heat3d
	.type  heat3d, @function
	.code 64
	.option att_syntax
	.option arch, avx2

heat3d:
	push   %r15
	push   %r14
	push   %r13
	push   %r12
	push   %rbp
	push   %rbx

	# Save arguments
	mov    %rdi, %r15   # r15 = tsteps
	mov    %rsi, %r12   # r12 = n
	mov    %rdx, %r13   # r13 = A
	mov    %rcx, %r14   # r14 = B

	# Compute n_minus_2
	mov    %r12, %r11
	sub    $2, %r11

	# Early return if n < 3 (though problem says n >= 3)
	cmp    $3, %r12
	jb     .Lepilogue

	# Precompute:
	# rbp = n * 8
	# rbx = n * n * 8
	lea    (, %r12, 8), %rbp    # rbp = n * 8
	mov    %r12, %rax
	imul   %r12, %rax
	lea    (, %rax, 8), %rbx    # rbx = n * n * 8

	# Time loop
	xor    %r8, %r8            # r8 = t = 0

.Ltime_loop:
	cmp    %r15, %r8
	jbe    .Ltime_done

	# ============ Phase 1: Update B from A ============
	mov    $1, %r9             # i = 1

.Lphase1_i:
	cmp    %r11, %r9
	ja     .Lphase1_done

	# Compute byte offset for slice i: i * n * n * 8
	mov    %r9, %rax
	imul   %r12, %rax
	imul   %r12, %rax
	shl    $3, %rax            # rax = i * n * n * 8

	# Source slice base (A)
	lea    (%r13, %rax), %rdi  # rdi = A + i*n*n*8  (base of A[i])

	# Dest slice base (B)
	lea    (%r14, %rax), %rsi  # rsi = B + i*n*n*8  (base of B[i])

	# j loop
	mov    $1, %rcx            # j = 1

.Lphase1_j:
	cmp    %r11, %rcx
	ja     .Lphase1_i_next

	# Compute byte offset for row j within slice: j * n * 8
	mov    %rcx, %rax
	imul   %r12, %rax
	shl    $3, %rax            # rax = j * n * 8

	# Advance rdi and rsi to point to [i][j][0]
	lea    (%rdi, %rax), %rdi
	lea    (%rsi, %rax), %rsi

	# Advance to k=1
	add    $8, %rdi            # rdi -> A[i][j][1]
	add    $8, %rsi            # rsi -> B[i][j][1]

	# Set up neighbor pointers (relative to center at k=1)
	# i+1 neighbor: + n*n*8
	lea    (%rdi, %rbx), %r8
	# i-1 neighbor: - n*n*8
	lea    (%rdi, %rbx, -1), %r9
	# j+1 neighbor: + n*8
	lea    (%rdi, %rbp), %r10
	# j-1 neighbor: - n*8
	lea    (%rdi, %rbp, -1), %r11

	# Count vector and scalar iterations
	mov    %r11, %rax
	shr    $3, %rax            # rax = (n-2) / 8
	mov    %r11, %rcx
	and    $7, %rcx            # rcx = (n-2) % 8

	# Vector loop
	jz     .Lphase1_scalar

.Lphase1_vec_body:
	# Load center and neighbors
	vmovupd (%rdi),   %ymm0   # center
	vmovupd (%r8),    %ymm1   # i+1
	vmovupd (%r9),    %ymm2   # i-1
	vmovupd (%r10),   %ymm3   # j+1
	vmovupd (%r11),   %ymm4   # j-1
	vmovupd -8(%rdi), %ymm5   # k-1
	vmovupd 8(%rdi),  %ymm6   # k+1

	# Sum all 6 neighbors
	vaddpd %ymm1, %ymm2, %ymm2   # i-1 + i+1
	vaddpd %ymm3, %ymm4, %ymm4   # j-1 + j+1
	vaddpd %ymm5, %ymm6, %ymm6   # k-1 + k+1
	vaddpd %ymm2, %ymm4, %ymm2   # (i-1+i+1) + (j-1+j+1)
	vaddpd %ymm6, %ymm2, %ymm2   # + (k-1+k+1)

	# Compute 2 * center
	vmovddup $2.0, %ymm7        # ymm7 = [2.0, 2.0, ..., 2.0]
	vmulpd %ymm0, %ymm7, %ymm7  # ymm7 = 2 * center

	# Add to neighbor sum
	vaddpd %ymm7, %ymm2, %ymm2  # ymm2 = neisum + 2*center

	# Multiply by 0.125
	vmovddup $0.125, %ymm7      # ymm7 = [0.125, 0.125, ..., 0.125]
	vmulpd %ymm7, %ymm2, %ymm2  # ymm2 = 0.125 * (neisum + 2*center)

	# Store to B
	vmovupd %ymm2, (%rsi)

	# Advance pointers by 64 bytes
	lea    64(%rdi),   %rdi
	lea    64(%rsi),   %rsi
	lea    64(%r8),    %r8
	lea    64(%r9),    %r9
	lea    64(%r10),   %r10
	lea    64(%r11),   %r11

	dec    %rax
	jnz    .Lphase1_vec_body

	# Scalar remainder
.Lphase1_scalar:
	jz     .Lphase1_j_next

.Lphase1_scalar_body:
	# Load center and neighbors
	movsd  (%rdi),   %xmm0   # center
	movsd  (%r8),    %xmm1   # i+1
	movsd  (%r9),    %xmm2   # i-1
	movsd  (%r10),   %xmm3   # j+1
	movsd  (%r11),   %xmm4   # j-1
	movsd  -8(%rdi), %xmm5   # k-1
	movsd  8(%rdi),  %xmm6   # k+1

	# Sum all 6 neighbors
	addsd  %xmm1, %xmm2      # i-1 + i+1
	addsd  %xmm3, %xmm4      # j-1 + j+1
	addsd  %xmm5, %xmm6      # k-1 + k+1
	addsd  %xmm4, %xmm2      # (i-1+i+1) + (j-1+j+1)
	addsd  %xmm6, %xmm2      # + (k-1+k+1)

	# Compute 2 * center
	movsd  $2.0, %xmm7       # 0x4000000000000000
	mulsd  %xmm0, %xmm7      # xmm7 = 2 * center

	# Add to neighbor sum
	addsd  %xmm7, %xmm2      # xmm2 = neisum + 2*center

	# Multiply by 0.125
	movsd  $0.125, %xmm7     # 0x3F10000000000000
	mulsd  %xmm7, %xmm2      # xmm2 = 0.125 * (neisum + 2*center)

	# Store to B
	movsd  %xmm2, (%rsi)

	# Advance pointers by 8 bytes
	lea    8(%rdi),   %rdi
	lea    8(%rsi),   %rsi
	lea    8(%r8),    %r8
	lea    8(%r9),    %r9
	lea    8(%r10),   %r10
	lea    8(%r11),   %r11

	dec    %rcx
	jnz    .Lphase1_scalar_body

.Lphase1_j_next:
	inc    %rcx
	jmp    .Lphase1_j

.Lphase1_i_next:
	inc    %r9
	jmp    .Lphase1_i

.Lphase1_done:
	# ============ Phase 2: Update A from B ============
	mov    $1, %r9             # i = 1

.Lphase2_i:
	cmp    %r11, %r9
	ja     .Lphase2_done

	# Compute byte offset for slice i
	mov    %r9, %rax
	imul   %r12, %rax
	imul   %r12, %rax
	shl    $3, %rax

	# Source slice base (B)
	lea    (%r14, %rax), %rdi  # rdi = B + i*n*n*8

	# Dest slice base (A)
	lea    (%r13, %rax), %rsi  # rsi = A + i*n*n*8

	# j loop
	mov    $1, %rcx            # j = 1

.Lphase2_j:
	cmp    %r11, %rcx
	ja     .Lphase2_i_next

	# Compute byte offset for row j
	mov    %rcx, %rax
	imul   %r12, %rax
	shl    $3, %rax

	# Advance to [i][j][0]
	lea    (%rdi, %rax), %rdi
	lea    (%rsi, %rax), %rsi

	# Advance to k=1
	add    $8, %rdi
	add    $8, %rsi

	# Set up neighbor pointers
	lea    (%rdi, %rbx), %r8
	lea    (%rdi, %rbx, -1), %r9
	lea    (%rdi, %rbp), %r10
	lea    (%rdi, %rbp, -1), %r11

	# Count iterations
	mov    %r11, %rax
	shr    $3, %rax
	mov    %r11, %rcx
	and    $7, %rcx

	# Vector loop
	jz     .Lphase2_scalar

.Lphase2_vec_body:
	vmovupd (%rdi),   %ymm0
	vmovupd (%r8),    %ymm1
	vmovupd (%r9),    %ymm2
	vmovupd (%r10),   %ymm3
	vmovupd (%r11),   %ymm4
	vmovupd -8(%rdi), %ymm5
	vmovupd 8(%rdi),  %ymm6

	vaddpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm3, %ymm4, %ymm4
	vaddpd %ymm5, %ymm6, %ymm6
	vaddpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm6, %ymm2, %ymm2

	vmovddup $2.0, %ymm7
	vmulpd %ymm0, %ymm7, %ymm7
	vaddpd %ymm7, %ymm2, %ymm2

	vmovddup $0.125, %ymm7
	vmulpd %ymm7, %ymm2, %ymm2

	vmovupd %ymm2, (%rsi)

	lea    64(%rdi),   %rdi
	lea    64(%rsi),   %rsi
	lea    64(%r8),    %r8
	lea    64(%r9),    %r9
	lea    64(%r10),   %r10
	lea    64(%r11),   %r11

	dec    %rax
	jnz    .Lphase2_vec_body

	# Scalar remainder
.Lphase2_scalar:
	jz     .Lphase2_j_next

.Lphase2_scalar_body:
	movsd  (%rdi),   %xmm0
	movsd  (%r8),    %xmm1
	movsd  (%r9),    %xmm2
	movsd  (%r10),   %xmm3
	movsd  (%r11),   %xmm4
	movsd  -8(%rdi), %xmm5
	movsd  8(%rdi),  %xmm6

	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm4
	addsd  %xmm5, %xmm6
	addsd  %xmm4, %xmm2
	addsd  %xmm6, %xmm2

	movsd  $2.0, %xmm7
	mulsd  %xmm0, %xmm7
	addsd  %xmm7, %xmm2

	movsd  $0.125, %xmm7
	mulsd  %xmm7, %xmm2

	movsd  %xmm2, (%rsi)

	lea    8(%rdi),   %rdi
	lea    8(%rsi),   %rsi
	lea    8(%r8),    %r8
	lea    8(%r9),    %r9
	lea    8(%r10),   %r10
	lea    8(%r11),   %r11

	dec    %rcx
	jnz    .Lphase2_scalar_body

.Lphase2_j_next:
	inc    %rcx
	jmp    .Lphase2_j

.Lphase2_i_next:
	inc    %r9
	jmp    .Lphase2_i

.Lphase2_done:
	# Next time step
	inc    %r8
	jmp    .Ltime_loop

.Ltime_done:
.Lepilogue:
	pop    %rbx
	pop    %rbp
	pop    %r12
	pop    %r13
	pop    %r14
	pop    %r15
	ret

	.size heat3d, .-heat3d
