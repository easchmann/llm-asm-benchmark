	.text
	.globl gemver
	.type gemver, @function
	.align 16

	# void gemver(long n, double alpha, double beta,
	#             double *A, const double *u1, const double *v1,
	#             const double *u2, const double *v2,
	#             double *w, double *x, const double *y, const double *z)
	#
	# Args:
	#   rdi = n
	#   rsi = A
	#   rdx = u1
	#   rcx = v1
	#   r8  = u2
	#   r9  = v2
	#   [rsp+8]  = w
	#   [rsp+16] = x
	#   [rsp+24] = y
	#   [rsp+32] = z
	#   xmm0 = alpha
	#   xmm1 = beta

gemver:
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	subq   $16, %rsp

	movq   8(%rsp),  %r10       # r10 = w
	movq   16(%rsp), %r11       # r11 = x
	movq   24(%rsp), %rbx       # rbx = y
	movq   32(%rsp), %r12       # r12 = z

	movq   %rdi, %r14           # r14 = n
	movq   %rsi, %r15           # r15 = A
	movq   %rdx, %r13           # r13 = u1
	movq   %rcx, %r12b          # wait, r12 is z. Let me use a different reg.
	# Actually r12 was set to z. Let me use rcx for v1 temporarily, or use r12 for v1 and reload z later.
	# Let me re-plan registers to avoid conflict.
	# n -> r14
	# A -> r15
	# u1 -> r13
	# v1 -> rcx (caller saved, but we can use it since we don't need it after loading to a reg)
	# Actually, let's just keep v1 in rcx, u2 in r8, v2 in r9.
	# w -> r10, x -> r11, y -> rbx, z -> r12
	# n4 -> rax
	# row idx -> rdi (we can reuse rdi since n is saved in r14)
	# col idx -> rsi (we can reuse rsi since A is saved in r15)

	movq   %rdi, %r14           # r14 = n
	movq   %rsi, %r15           # r15 = A
	movq   %rdx, %r13           # r13 = u1
	# rcx = v1
	# r8 = u2
	# r9 = v2
	movq   8(%rsp),  %r10       # r10 = w
	movq   16(%rsp), %r11       # r11 = x
	movq   24(%rsp), %rbx       # rbx = y
	movq   32(%rsp), %r12       # r12 = z

	movq   %r14, %rax
	andq   $-4, %rax            # rax = n & -4 = n4

	# ============================================================
	# STEP 1: A += u1*v1^T + u2*v2^T
	# ============================================================
	movq   $0, %rdi             # rdi = row i
.Ls1_row:
	cmpq   %r14, %rdi
	je     .Ls1_done

	# rdx = &A[i*n]
	movq   %rdi, %rdx
	imulq  %r14, %rdx
	shlq   $3, %rdx
	addq   %r15, %rdx

	# Broadcast u1[i] and u2[i]
	movsd  (%r13,%rdi,8), %xmm2
	vbroadcastsd %xmm2, %ymm2
	movsd  (%r8,%rdi,8), %xmm3
	vbroadcastsd %xmm3, %ymm3

	# Vector loop over columns
	movq   $0, %rsi             # rsi = col j
.Ls1_vec:
	cmpq   %rax, %rsi
	jge    .Ls1_tail
	vmovupd (%rdx,%rsi,8), %ymm4
	vmovupd (%rcx,%rsi,8), %ymm5   # v1[j..j+3]
	vmovupd (%r9,%rsi,8), %ymm6    # v2[j..j+3]

	vmulpd  %ymm5, %ymm2, %ymm7     # u1[i] * v1[j..j+3]
	vmulpd  %ymm6, %ymm3, %ymm5     # u2[i] * v2[j..j+3]
	vaddpd  %ymm7, %ymm4, %ymm4     # A + u1*v1
	vaddpd  %ymm5, %ymm4, %ymm4     # + u2*v2
	vmovupd %ymm4, (%rdx,%rsi,8)

	addq   $32, %rsi
	jmp    .Ls1_vec
.Ls1_tail:
	# Scalar tail for remaining columns
	movq   %rax, %rsi           # rsi = n4
.Ls1_scalar:
	cmpq   %r14, %rsi
	je     .Ls1_next_row
	movsd  (%r13,%rdi,8), %xmm4  # u1[i]
	movsd  (%rcx,%rsi,8), %xmm5  # v1[j]
	mulsd  %xmm4, %xmm5           # u1[i]*v1[j]
	movsd  (%r8,%rdi,8), %xmm6   # u2[i]
	movsd  (%r9,%rsi,8), %xmm7   # v2[j]
	mulsd  %xmm6, %xmm7           # u2[i]*v2[j]
	addsd  %xmm7, %xmm5            # sum of the two products
	movsd  (%rdx,%rsi,8), %xmm4   # A[i][j]
	addsd  %xmm5, %xmm4
	movsd  %xmm4, (%rdx,%rsi,8)
	addq   $8, %rsi
	jmp    .Ls1_scalar

.Ls1_next_row:
	addq   $1, %rdi
	jmp    .Ls1_row
.Ls1_done:

	# ============================================================
	# STEP 2: x += beta * A^T * y
	# ============================================================
	movq   $0, %rdi             # rdi = row r of A
.Ls2_row:
	cmpq   %r14, %rdi
	je     .Ls2_done

	# t = beta * y[r], broadcast
	movsd  (%rbx,%rdi,8), %xmm2
	mulsd  %xmm1, %xmm2        # beta * y[r]
	vbroadcastsd %xmm2, %ymm2

	# rdx = &A[r*n]
	movq   %rdi, %rdx
	imulq  %r14, %rdx
	shlq   $3, %rdx
	addq   %r15, %rdx

	# Vector loop over columns
	movq   $0, %rsi             # rsi = col c
.Ls2_vec:
	cmpq   %rax, %rsi
	jge    .Ls2_tail
	vmovupd (%rdx,%rsi,8), %ymm4   # A[r][c..c+3]
	vmulpd  %ymm4, %ymm2, %ymm4     # t * A[r][c..c+3]
	vmovupd (%r11,%rsi,8), %ymm5   # x[c..c+3]
	vaddpd  %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%r11,%rsi,8)
	addq   $32, %rsi
	jmp    .Ls2_vec
.Ls2_tail:
	movq   %rax, %rsi
.Ls2_scalar:
	cmpq   %r14, %rsi
	je     .Ls2_next_row
	movsd  (%rdx,%rsi,8), %xmm4
	movsd  (%rbx,%rdi,8), %xmm5
	mulsd  %xmm1, %xmm5
	mulsd  %xmm5, %xmm4
	movsd  (%r11,%rsi,8), %xmm6
	addsd  %xmm4, %xmm6
	movsd  %xmm6, (%r11,%rsi,8)
	addq   $8, %rsi
	jmp    .Ls2_scalar
.Ls2_next_row:
	addq   $1, %rdi
	jmp    .Ls2_row
.Ls2_done:

	# ============================================================
	# STEP 3: x += z
	# ============================================================
	movq   $0, %rdi
.Ls3_vec:
	cmpq   %rax, %rdi
	jge    .Ls3_tail
	vmovupd (%r11,%rdi,8), %ymm4
	vmovupd (%r12,%rdi,8), %ymm5
	vaddpd  %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%r11,%rdi,8)
	addq   $32, %rdi
	jmp    .Ls3_vec
.Ls3_tail:
	movq   %rax, %rdi
.Ls3_scalar:
	cmpq   %r14, %rdi
	je     .Ls3_done
	movsd  (%r11,%rdi,8), %xmm4
	movsd  (%r12,%rdi,8), %xmm5
	addsd  %xmm5, %xmm4
	movsd  %xmm4, (%r11,%rdi,8)
	addq   $8, %rdi
	jmp    .Ls3_scalar
.Ls3_done:

	# ============================================================
	# STEP 4: w += alpha * A * x
	# ============================================================
	movq   $0, %rdi             # rdi = row i
.Ls4_row:
	cmpq   %r14, %rdi
	je     .Ls4_done

	# rdx = &A[i*n]
	movq   %rdi, %rdx
	imulq  %r14, %rdx
	shlq   $3, %rdx
	addq   %r15, %rdx

	# Compute dot product of A row i with x
	# Use 4-lane vector sum and reduce
	movsd  $0.0, %xmm4         # accumulator
	movq   $0, %rsi
.Ls4_vec:
	cmpq   %rax, %rsi
	jge    .Ls4_scalar
	vmovupd (%rdx,%rsi,8), %ymm5
	vmovupd (%r11,%rsi,8), %ymm6
	vmulpd  %ymm5, %ymm6, %ymm7
	# Horizontal add to reduce ymm7 to a single double
	haddps  %ymm7, %ymm7, %ymm7    # [0+2, 1+3, 0+2, 1+3]
	haddps  %ymm7, %ymm7, %ymm7    # [(0+2)+(1+3), ...]
	movsd   %ymm7, %xmm7            # extract low double
	addsd   %xmm7, %xmm4
	addq    $32, %rsi
	jmp     .Ls4_vec
.Ls4_scalar:
	movq   %rax, %rsi
.Ls4_scalar_loop:
	cmpq   %r14, %rsi
	je     .Ls4_accumulate
	movsd  (%rdx,%rsi,8), %xmm5
	movsd  (%r11,%rsi,8), %xmm6
	mulsd  %xmm5, %xmm6
	addsd  %xmm6, %xmm4
	addq   $8, %rsi
	jmp    .Ls4_scalar_loop
.Ls4_accumulate:
	# w[i] += alpha * dot
	mulsd  %xmm0, %xmm4
	movsd  (%r10,%rdi,8), %xmm5
	addsd  %xmm4, %xmm5
	movsd  %xmm5, (%r10,%rdi,8)
	addq   $1, %rdi
	jmp    .Ls4_row
.Ls4_done:

	# Epilogue
	addq   $16, %rsp
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	vzeroupper
	ret

	.size gemver, .-gemver
