	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V ABI (x86-64 Linux):
#   Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B
#   Float args:   xmm0=alpha, xmm1=beta
#   Stack:        [rsp+0]=C, [rsp+8]=D

mm2:
	push %rbp
	mov  %rsp, %rbp
	sub  $112, %rsp        # space for locals + alignment

	# Save arguments to stack
	movsd %xmm0, -8(%rbp)       # alpha
	movsd %xmm1, -16(%rbp)      # beta
	mov   %rdi, -24(%rbp)       # ni
	mov   %rsi, -32(%rbp)       # nj
	mov   %rdx, -40(%rbp)       # nk
	mov   %rcx, -48(%rbp)       # nl
	mov   %r8,  -56(%rbp)       # tmp
	mov   %r9,  -64(%rbp)       # A
	mov   %r10, -72(%rbp)       # B
	# C and D were on the stack at entry: [rsp+0] and [rsp+8]
	# After push rbp and sub rsp,112, original rsp is at rsp+8+112 = rsp+120
	mov   120(%rsp), -80(%rbp)  # C
	mov   128(%rsp), -88(%rbp)  # D

	# Load into callee-saved and other registers
	mov   -24(%rbp), %r12       # r12 = ni
	mov   -32(%rbp), %r13       # r13 = nj
	mov   -40(%rbp), %r14       # r14 = nk
	mov   -48(%rbp), %r15       # r15 = nl
	mov   -56(%rbp), %r11       # r11 = tmp
	mov   -64(%rbp), %rbx       # rbx = A
	mov   -72(%rbp), %r10       # r10 = B
	mov   -80(%rbp), %r8        # r8  = C
	mov   -88(%rbp), %r9        # r9  = D

	# Load alpha and beta into xmm registers for use
	movsd -8(%rbp), %xmm0       # xmm0 = alpha
	movsd -16(%rbp), %xmm1      # xmm1 = beta

	# ============================
	# Phase 1: tmp = alpha * (A * B)
	# tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	# ============================

	# Outer loop: i from 0 to ni-1
	mov  $0, %rax                # rax = i
	jmp  .p1_i_check

.p1_i_body:
	# Middle loop: j from 0 to nj-1
	mov  $0, %rcx                # rcx = j
	jmp  .p1_j_check

.p1_j_body:
	# Inner loop: compute dot product of A row i and B column j
	vxorps %xmm2, %xmm2, %xmm2   # xmm2 = sum = 0.0
	mov  $0, %rdx                # rdx = k

	# Pointers
	# A row i starts at A + i*nk
	mov  %r14, %rsi              # rsi = nk
	imul %rax, %rsi              # rsi = i * nk
	lea  (%rbx,%rsi,8), %r13b    # r13b = &A[i*nk]  (using r13 as temp, but r13 is nj)
	# Actually let me use different registers to avoid clobbering nj
	# Let me use rax for i, rcx for j, rdx for k
	# I'll compute pointers with r11, r10, etc. but those are tmp, B...
	# Let me just use rax for i, and compute offsets carefully.

	# Restart inner loop with cleaner register usage:
	# rax = i, rcx = j, rdx = k
	# I need: A + i*nk + k, and B + k*nj + j
	# Let me save i and j in r12 and r13 temporarily? No, r12=ni, r13=nj.
	# Let me use the stack or just be careful.

	# For the inner loop, I'll use:
	#   rdx = k counter
	#   r13 = A row base (A + i*nk)  -- but r13 is nj, so I'll save nj temporarily
	#   Actually, let me just recompute. It's simpler.

	# Inner loop:
	#   for k = 0 to nk-1:
	#     sum += A[i*nk+k] * B[k*nj+j]
	#   tmp[i*nj+j] = alpha * sum

	mov  $0, %rdx                # rdx = k
	jmp  .p1_k_check

.p1_k_body:
	# Load A[i*nk + k]
	mov  %r14, %rsi              # rsi = nk
	imul %rax, %rsi              # rsi = i * nk
	add  %rdx, %rsi              # rsi = i*nk + k
	movsd (%rbx,%rsi,8), %xmm3   # xmm3 = A[i*nk+k]

	# Load B[k*nj + j]
	mov  %r13, %rsi              # rsi = nj
	imul %rdx, %rsi              # rsi = k * nj
	add  %rcx, %rsi              # rsi = k*nj + j
	movsd (%r10,%rsi,8), %xmm4   # xmm4 = B[k*nj+j]

	# sum += A_val * B_val
	mulsd %xmm4, %xmm3           # xmm3 = A_val * B_val
	addsd %xmm3, %xmm2           # xmm2 = sum

	# Next k
	add  $1, %rdx

.p1_k_check:
	mov  %r14, %rsi              # rsi = nk
	cmp  %rsi, %rdx
	jl   .p1_k_body

	# Multiply sum by alpha and store to tmp[i*nj+j]
	mulsd %xmm0, %xmm2           # xmm2 = alpha * sum

	# Store to tmp[i*nj + j]
	mov  %r13, %rsi              # rsi = nj
	imul %rax, %rsi              # rsi = i * nj
	add  %rcx, %rsi              # rsi = i*nj + j
	movsd %xmm2, (%r11,%rsi,8)  # tmp[i*nj+j] = alpha*sum

	# Next j
	add  $1, %rcx

.p1_j_check:
	mov  %r13, %rsi              # rsi = nj
	cmp  %rsi, %rcx
	jl   .p1_j_body

	# Next i
	add  $1, %rax

.p1_i_check:
	mov  %r12, %rsi              # rsi = ni
	cmp  %rsi, %rax
	jl   .p1_i_body

	# ============================
	# Phase 2: D = tmp * C + beta * D
	# D[i*nl + l] = sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l] + beta * D[i*nl+l]
	# ============================

	# Outer loop: i from 0 to ni-1
	mov  $0, %rax                # rax = i
	jmp  .p2_i_check

.p2_i_body:
	# Middle loop: l from 0 to nl-1
	mov  $0, %rcx                # rcx = l
	jmp  .p2_l_check

.p2_l_body:
	# Inner loop: compute sum over j of tmp[i*nj+j] * C[j*nl+l]
	vxorps %xmm2, %xmm2, %xmm2   # xmm2 = sum = 0.0
	mov  $0, %rdx                # rdx = j

	jmp  .p2_j_check

.p2_j_body:
	# Load tmp[i*nj + j]
	mov  %r13, %rsi              # rsi = nj
	imul %rax, %rsi              # rsi = i * nj
	add  %rdx, %rsi              # rsi = i*nj + j
	movsd (%r11,%rsi,8), %xmm3   # xmm3 = tmp[i*nj+j]

	# Load C[j*nl + l]
	mov  %r15, %rsi              # rsi = nl
	imul %rdx, %rsi              # rsi = j * nl
	add  %rcx, %rsi              # rsi = j*nl + l
	movsd (%r8,%rsi,8), %xmm4    # xmm4 = C[j*nl+l]

	# sum += tmp_val * C_val
	mulsd %xmm4, %xmm3           # xmm3 = tmp_val * C_val
	addsd %xmm3, %xmm2           # xmm2 = sum

	# Next j
	add  $1, %rdx

.p2_j_check:
	mov  %r13, %rsi              # rsi = nj
	cmp  %rsi, %rdx
	jl   .p2_j_body

	# D[i*nl+l] = sum + beta * D[i*nl+l]
	mov  %r15, %rsi              # rsi = nl
	imul %rax, %rsi              # rsi = i * nl
	add  %rcx, %rsi              # rsi = i*nl + l

	# Load old D value
	movsd (%r9,%rsi,8), %xmm3    # xmm3 = old D[i*nl+l]
	mulsd %xmm1, %xmm3           # xmm3 = beta * old D
	addsd %xmm2, %xmm3           # xmm3 = sum + beta * old D
	movsd %xmm3, (%r9,%rsi,8)    # D[i*nl+l] = sum + beta * old D

	# Next l
	add  $1, %rcx

.p2_l_check:
	mov  %r15, %rsi              # rsi = nl
	cmp  %rsi, %rcx
	jl   .p2_l_body

	# Next i
	add  $1, %rax

.p2_i_check:
	mov  %r12, %rsi              # rsi = ni
	cmp  %rsi, %rax
	jl   .p2_i_body

	# Epilogue
	leave
	ret

	.size mm2, .-mm2
