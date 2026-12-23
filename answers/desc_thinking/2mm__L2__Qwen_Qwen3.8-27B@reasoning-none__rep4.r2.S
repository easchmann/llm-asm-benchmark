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
	sub  $120, %rsp

	# Save C and D from the stack (they are at original rsp, which is now rbp+8)
	# After push rbp: rsp decreased by 8
	# After sub rsp, 120: rsp decreased by 120 more
	# Original rsp is at rbp + 8
	# C was at original rsp + 0, D at original rsp + 8
	mov  8(%rbp), %rcx       # rcx = C (saved to rcx temporarily, but rcx will be used as loop var)
	mov  16(%rbp), %rax      # rax = D (save to rax temporarily)
	
	# Now save all arguments to memory for safe access
	# Let's use a cleaner approach: save to rbp-relative locations
	movq %rdi, -8(%rbp)      # ni
	movq %rsi, -16(%rbp)     # nj
	movq %rdx, -24(%rbp)     # nk
	movq %rcx, -32(%rbp)     # nl
	movq %r8,  -40(%rbp)     # tmp
	movq %r9,  -48(%rbp)     # A
	movq %r10, -56(%rbp)     # B
	movq %rcx, -64(%rbp)     # C (wait, we overwrote rcx above, let me fix)
	
	# I made a mistake. Let me redo this more carefully.
	# Let me restructure.
	
	# Actually, let me just use a simpler approach with stack slots.
	# Let me restart the function body cleanly.
	
	# I'll use the following stack layout (relative to rbp):
	# -8:  ni
	# -16: nj
	# -24: nk
	# -32: nl
	# -40: tmp ptr
	# -48: A ptr
	# -56: B ptr
	# -64: C ptr
	# -72: D ptr
	# -80: alpha (8 bytes)
	# -88: beta (8 bytes)
	
	# But I've already messed up the registers. Let me use a different approach.
	# Let me just carefully save everything at the start.
	
	# Since I've already modified some registers, let me just reload C and D properly.
	# Original rsp is at rbp+8. C is at (rbp+8)+0 = rbp+8, D is at (rbp+8)+8 = rbp+16.
	
	mov  8(%rbp), %r15       # r15 = C
	mov  16(%rbp), %r14      # r14 = D
	
	# Now save all to stack
	movq %rdi, -8(%rbp)      # ni
	movq %rsi, -16(%rbp)     # nj
	movq %rdx, -24(%rbp)     # nk
	movq %rcx, -32(%rbp)     # nl
	movq %r8,  -40(%rbp)     # tmp
	movq %r9,  -48(%rbp)     # A
	movq %r10, -56(%rbp)     # B
	movq %r15, -64(%rbp)     # C
	movq %r14, -72(%rbp)     # D
	movsd %xmm0, -80(%rbp)   # alpha
	movsd %xmm1, -88(%rbp)   # beta
	
	# Load into callee-saved registers for the main loops
	mov  -8(%rbp), %r12      # r12 = ni
	mov  -16(%rbp), %r13     # r13 = nj
	mov  -24(%rbp), %r14     # r14 = nk
	mov  -32(%rbp), %r15     # r15 = nl
	mov  -40(%rbp), %rbx     # rbx = tmp
	mov  -48(%rbp), %r10     # r10 = A
	mov  -56(%rbp), %r8      # r8 = B
	mov  -64(%rbp), %rcx     # rcx = C
	mov  -72(%rbp), %r9      # r9 = D
	movsd -80(%rbp), %xmm0   # xmm0 = alpha
	movsd -88(%rbp), %xmm1   # xmm1 = beta

	# ============================
	# Phase 1: tmp = alpha * (A * B)
	# tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	# ============================

	mov  $0, %rax            # rax = i
	jmp  .p1_i_check

.p1_i_body:
	mov  $0, %r11            # r11 = j
	jmp  .p1_j_check

.p1_j_body:
	vxorps %xmm2, %xmm2, %xmm2   # xmm2 = sum = 0.0
	mov  $0, %rdx            # rdx = k

	jmp  .p1_k_check

.p1_k_body:
	# Load A[i*nk + k]
	mov  %r14, %rsi          # rsi = nk
	imul %rax, %rsi          # rsi = i * nk
	add  %rdx, %rsi          # rsi = i*nk + k
	movsd (%r10,%rsi,8), %xmm3   # xmm3 = A[i*nk+k]

	# Load B[k*nj + j]
	mov  %r13, %rsi          # rsi = nj
	imul %rdx, %rsi          # rsi = k * nj
	add  %r11, %rsi          # rsi = k*nj + j
	movsd (%r8,%rsi,8), %xmm4   # xmm4 = B[k*nj+j]

	# sum += A_val * B_val
	mulsd %xmm4, %xmm3           # xmm3 = A_val * B_val
	addsd %xmm3, %xmm2           # xmm2 = sum

	add  $1, %rdx               # k++

.p1_k_check:
	mov  %r14, %rsi              # rsi = nk
	cmp  %rsi, %rdx
	jl   .p1_k_body

	# Multiply sum by alpha and store to tmp[i*nj+j]
	mulsd %xmm0, %xmm2           # xmm2 = alpha * sum

	mov  %r13, %rsi              # rsi = nj
	imul %rax, %rsi              # rsi = i * nj
	add  %r11, %rsi              # rsi = i*nj + j
	movsd %xmm2, (%rbx,%rsi,8)  # tmp[i*nj+j] = alpha*sum

	add  $1, %r11               # j++

.p1_j_check:
	mov  %r13, %rsi              # rsi = nj
	cmp  %rsi, %r11
	jl   .p1_j_body

	add  $1, %rax               # i++

.p1_i_check:
	mov  %r12, %rsi              # rsi = ni
	cmp  %rsi, %rax
	jl   .p1_i_body

	# ============================
	# Phase 2: D = tmp * C + beta * D
	# D[i*nl + l] = sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l] + beta * D[i*nl+l]
	# ============================

	mov  $0, %rax                # rax = i
	jmp  .p2_i_check

.p2_i_body:
	mov  $0, %r11                # r11 = l
	jmp  .p2_l_check

.p2_l_body:
	vxorps %xmm2, %xmm2, %xmm2   # xmm2 = sum = 0.0
	mov  $0, %rdx                # rdx = j

	jmp  .p2_j_check

.p2_j_body:
	# Load tmp[i*nj + j]
	mov  %r13, %rsi              # rsi = nj
	imul %rax, %rsi              # rsi = i * nj
	add  %rdx, %rsi              # rsi = i*nj + j
	movsd (%rbx,%rsi,8), %xmm3   # xmm3 = tmp[i*nj+j]

	# Load C[j*nl + l]
	mov  %r15, %rsi              # rsi = nl
	imul %rdx, %rsi              # rsi = j * nl
	add  %r11, %rsi              # rsi = j*nl + l
	movsd (%rcx,%rsi,8), %xmm4   # xmm4 = C[j*nl+l]

	# sum += tmp_val * C_val
	mulsd %xmm4, %xmm3           # xmm3 = tmp_val * C_val
	addsd %xmm3, %xmm2           # xmm2 = sum

	add  $1, %rdx               # j++

.p2_j_check:
	mov  %r13, %rsi              # rsi = nj
	cmp  %rsi, %rdx
	jl   .p2_j_body

	# D[i*nl+l] = sum + beta * D[i*nl+l]
	mov  %r15, %rsi              # rsi = nl
	imul %rax, %rsi              # rsi = i * nl
	add  %r11, %rsi              # rsi = i*nl + l

	movsd (%r9,%rsi,8), %xmm3    # xmm3 = old D[i*nl+l]
	mulsd %xmm1, %xmm3           # xmm3 = beta * old D
	addsd %xmm2, %xmm3           # xmm3 = sum + beta * old D
	movsd %xmm3, (%r9,%rsi,8)    # D[i*nl+l] = sum + beta * old D

	add  $1, %r11               # l++

.p2_l_check:
	mov  %r15, %rsi              # rsi = nl
	cmp  %rsi, %r11
	jl   .p2_l_body

	add  $1, %rax               # i++

.p2_i_check:
	mov  %r12, %rsi              # rsi = ni
	cmp  %rsi, %rax
	jl   .p2_i_body

	leave
	ret

	.size mm2, .-mm2
