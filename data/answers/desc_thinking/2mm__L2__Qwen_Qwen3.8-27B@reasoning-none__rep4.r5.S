	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V ABI (x86-64 Linux):
#   Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B
#   Float args:   xmm0=alpha, xmm1=beta
#   Stack:        [rsp+0]=C, [rsp+8]=D

mm2:
	# Prologue: save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov  %rsp, %rbp

	# Allocate space on stack for: A_ptr, B_ptr, C_ptr, D_ptr, alpha, beta
	sub  $48, %rsp

	# Save pointers to stack
	mov  %r9,  0(%rsp)       # A
	mov  %r10, 8(%rsp)      # B

	# After 6 pushes, original_rsp = rbp + 48
	# C is at original_rsp + 0 = rbp + 48
	# D is at original_rsp + 8 = rbp + 56

	mov  48(%rbp), 16(%rsp)  # C
	mov  56(%rbp), 24(%rsp)  # D

	# Save floating point args
	movsd %xmm0, 32(%rsp)   # alpha
	movsd %xmm1, 40(%rsp)   # beta

	# Set up loop variables in callee-saved registers
	mov  %rdi, %r12          # r12 = ni
	mov  %rsi, %rbx          # rbx = nj
	mov  %rdx, %r13          # r13 = nk
	mov  %rcx, %r14          # r14 = nl
	mov  %r8,  %r15          # r15 = tmp

	# ============================
	# Phase 1: tmp = alpha * (A * B)
	# tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	# ============================
	mov  $0, %r11            # r11 = i
	cmp  %r12, %r11
	je   .Lphase1_done

.Lp1_i_loop:
	# For each i, compute tmp[i*nj + j] for all j
	# tmp_ptr for this row = r15 + i*nj*8
	mov  %rbx, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  %r15, %rsi
	mov  %rsi, %rax         # rax = &tmp[i*nj]

	# A row pointer: A + i*nk*8
	mov  %r13, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  0(%rsp), %rsi      # A + i*nk*8
	mov  %rsi, %rcx         # rcx = &A[i*nk]

	mov  $0, %rdx           # rdx = j
	cmp  %rbx, %rdx
	je   .Lp1_i_next

.Lp1_j_loop:
	# Compute dot product of A row i and B column j
	vxorps %xmm5, %xmm5, %xmm5   # sum = 0
	mov  $0, %r8              # r8 = k
	cmp  %r13, %r8
	je   .Lp1_j_mult

.Lp1_k_loop:
	# Load A[i*nk + k] = [rcx + k*8]
	movsd (%rcx,%r8,8), %xmm6   # A_val

	# Load B[k*nj + j]: B + k*nj + j
	mov  %rbx, %rsi
	imul %r8, %rsi
	add  %rdx, %rsi
	shl  $3, %rsi
	add  8(%rsp), %rsi          # B + (k*nj+j)*8
	movsd (%rsi), %xmm7         # B_val

	mulsd %xmm7, %xmm6          # A_val * B_val
	addsd %xmm6, %xmm5          # sum += A_val*B_val

	inc %r8
	cmp %r13, %r8
	jl  .Lp1_k_loop

.Lp1_j_mult:
	# Multiply by alpha
	movsd 32(%rsp), %xmm6        # alpha
	mulsd %xmm6, %xmm5           # alpha * sum

	# Store to tmp[i*nj + j]
	movsd %xmm5, (%rax,%rdx,8)

	inc %rdx
	cmp %rbx, %rdx
	jl  .Lp1_j_loop

.Lp1_i_next:
	inc %r11
	cmp %r12, %r11
	jl  .Lp1_i_loop

.Lphase1_done:
	# ============================
	# Phase 2: D = tmp * C + beta * D
	# D[i*nl + l] = sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l] + beta * D[i*nl+l]
	# ============================
	mov  $0, %r11            # r11 = i
	cmp  %r12, %r11
	je   .Lphase2_done

.Lp2_i_loop:
	# For each i
	# tmp row pointer
	mov  %rbx, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  %r15, %rsi
	mov  %rsi, %rax          # rax = &tmp[i*nj]

	# D row pointer
	mov  %r14, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  24(%rsp), %rsi
	mov  %rsi, %rcx          # rcx = &D[i*nl]

	mov  $0, %rdx           # rdx = l
	cmp  %r14, %rdx
	je   .Lp2_i_next

.Lp2_l_loop:
	# Compute sum_{j} tmp[i*nj+j] * C[j*nl+l]
	vxorps %xmm5, %xmm5, %xmm5   # sum = 0
	mov  $0, %r8              # r8 = j
	cmp  %rbx, %r8
	je   .Lp2_l_apply

.Lp2_j_loop:
	# Load tmp[i*nj + j] = [rax + j*8]
	movsd (%rax,%r8,8), %xmm6   # tmp_val

	# Load C[j*nl + l]: C + j*nl + l
	mov  %r14, %rsi
	imul %r8, %rsi
	add  %rdx, %rsi
	shl  $3, %rsi
	add  16(%rsp), %rsi         # C + (j*nl+l)*8
	movsd (%rsi), %xmm7         # C_val

	mulsd %xmm7, %xmm6          # tmp_val * C_val
	addsd %xmm6, %xmm5          # sum +=

	inc %r8
	cmp %rbx, %r8
	jl  .Lp2_j_loop

.Lp2_l_apply:
	# D[i*nl+l] = sum + beta * D[i*nl+l]
	mov  %r14, %rsi
	imul %r11, %rsi
	shl  $3, %rsi
	add  %rdx, %rsi
	shl  $3, %rsi
	add  24(%rsp), %rsi         # &D[i*nl+l]

	movsd (%rsi), %xmm6         # old D
	movsd 40(%rsp), %xmm7       # beta
	mulsd %xmm7, %xmm6          # beta * old D
	addsd %xmm5, %xmm6          # sum + beta*old_D
	movsd %xmm6, (%rsi)         # store

	inc %rdx
	cmp %r14, %rdx
	jl  .Lp2_l_loop

.Lp2_i_next:
	inc %r11
	cmp %r12, %r11
	jl  .Lp2_i_loop

.Lphase2_done:
	# Epilogue
	add  $48, %rsp
	leave
	ret

	.size mm2, .-mm2
