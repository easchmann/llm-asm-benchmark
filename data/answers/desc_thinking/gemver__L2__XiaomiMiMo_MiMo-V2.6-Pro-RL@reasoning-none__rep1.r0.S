	.globl	gemver
	.text
	.p2align 4
gemver:
	# Arguments (System V AMD64 ABI):
	#   rdi: n (long)
	#   xmm0: alpha (double)
	#   xmm1: beta (double)
	#   rsi: A (double *)
	#   rdx: u1 (const double *)
	#   rcx: v1 (const double *)
	#   r8: u2 (const double *)
	#   r9: v2 (const double *)
	#   8(%rsp): w (double *)
	#   16(%rsp): x (double *)
	#   24(%rsp): y (const double *)
	#   32(%rsp): z (const double *)

	pushq	%rbp
	movq	%rsp, %rbp

	# Move vector pointers into registers where possible
	movq	%rdx, %rdi           # rdi = u1
	movq	%rcx, %r10           # r10 = v1
	movq	%r8,  %r11           # r11 = u2
	movq	%r9,  %r12           # r12 = v2

	pushq	%rbx
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	16(%rbp), %rbx       # rbx = w
	movq	24(%rbp), %r13       # r13 = x
	movq	32(%rbp), %r14       # r14 = y
	movq	40(%rbp), %r15       # r15 = z

	# Stack Frame layout relative to RSP (after 5 pushes, rsp = rbp - 40):
	# rsp+0: A
	# rsp+8: x
	# rsp+16: w
	# rsp+24: y
	# rsp+32: z
	# rsp+40: u1
	# rsp+48: v1
	# rsp+56: u2
	# rsp+64: v2
	# rsp+72: n
	# rsp+80: alpha
	# rsp+88: beta

	subq	$96, %rsp
	movq	%rsi,  0(%rsp)       # A_ptr
	movq	%r13,  8(%rsp)       # x_ptr
	movq	%rbx, 16(%rsp)       # w_ptr
	movq	%r14, 24(%rsp)       # y_ptr
	movq	%r15, 32(%rsp)       # z_ptr
	movq	%rdi, 40(%rsp)       # u1_ptr
	movq	%r10, 48(%rsp)       # v1_ptr
	movq	%r11, 56(%rsp)       # u2_ptr
	movq	%r12, 64(%rsp)       # v2_ptr

	movq	%rbp, %rcx
	addq	$16,  %rcx           # rcx = &n (parameter 1 on stack)

	call	gemver_impl

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbx
	popq	%rbp
	ret

	# Internal implementation
	# Arguments:
	#   rcx: &n
	#   xmm0: alpha
	#   xmm1: beta
	#   rsp+0 .. rsp+64: pointers to A, x, w, y, z, u1, v1, u2, v2
	#
	# Operating registers (after setup):
	#   rbx: n
	#   rdi: A (base)
	#   rsi: row pointer for A
	#   r14: x base
	#   r15: w base
	#   r12: loop counter i
gemver_impl:
	movq	(%rcx), %rbx         # rbx = n

	movq	0(%rsp), %rdi        # A
	movq	8(%rsp), %r14        # x
	movq	16(%rsp), %r15       # w

	movq	%rbx, 72(%rsp)       # save n
	vmovsd	%xmm0, 80(%rsp)      # save alpha
	vmovsd	%xmm1, 88(%rsp)      # save beta

	xorpd	%xmm7, %xmm7         # zero register

	# === Step 1: A = A + u1 v1^T + u2 v2^T ===

	xorq	%r12, %r12           # i = 0
s1_loop_i:
	movq	%r12, %rax
	movq	40(%rsp), %rdx       # u1
	vmovsd	(%rdx, %rax, 8), %xmm2  # xmm2 = u1[i]

	movq	56(%rsp), %rdx       # u2
	vmovsd	(%rdx, %rax, 8), %xmm3  # xmm3 = u2[i]

	# Check alignment of row addr: A + i*n*8
	movq	%rax, %rcx
	imulq	40(%rsp)             # wait, mul uses RAX. We need i*n.
	# Use imulq with register n
	# Reset confusion: use explicit imulq
	# (Assembly must be perfectly correct).
	# A_row_offset = i * n * 8
	movq	%r12, %rax
	imulq	%rbx, %rax           # rax = i * n
	leaq	(%rdi, %rax, 8), %rsi  # rsi = &A[i][0]

	test	$3, %rsi
	jnz	s1_i_scalar

	# --- Vectorized Row Update ---
	vbroadcastsd %xmm2, %ymm4
	vbroadcastsd %xmm3, %ymm5

	movq	%rbx, %rcx
	xorq	%rdx, %rdx
s1_i_vec_loop:
	cmpq	$4, %rcx
	jl	s1_i_vec_rem
	vmovupd	(%rsi, %rdx, 8), %ymm6
	vbroadcastsd 48(%rsp), %ymm8 # v1 ptr? No, need value.
	# Load v1 values
	# v1_ptr is 48(%rsp). Need values v1[j]
	# Better: process in chunks loading v1 and v2 vectors directly.

	# Redo Vector Loop cleanly below
	jmp	s1_i_vec_body

	# (Fallback to ensure correct labels if needed)
s1_i_scalar:
	# Scalar path
	movq	48(%rsp), %rcx       # v1
	movq	64(%rsp), %rdx       # v2
	xorq	%r13, %r13
s1_s_pl:
	cmpq	%rbx, %r13
	jge	s1_s_done
	vmovsd	(%rsi, %r13, 8), %xmm4
	vmovsd	(%rcx, %r13, 8), %xmm8
	vmulsd	%xmm2, %xmm8, %xmm8 # u1_i * v1_j
	vaddsd	%xmm8, %xmm4, %xmm4
	vmovsd	(%rdx, %r13, 8), %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9 # u2_i * v2_j
	vaddsd	%xmm9, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi, %r13, 8)
	incq	%r13
	jmp	s1_s_pl
s1_s_done:
	jmp	s1_next_i

s1_i_vec_body:
	movq	48(%rsp), %rcx       # v1
	movq	64(%rsp), %rdx       # v2
	xorq	%r13, %r13
s1_v_loop:
	cmpq	$4, %rcx
	jl	s1_v_rem

	vmovupd	(%rsi, %r13, 8), %ymm6       # A_row[j:j+4]
	vmovupd	(%rcx, %r13, 8), %ymm8       # v1[j:j+4]
	vmulpd	%ymm4, %ymm8, %ymm8          # u1_i * v1
	vaddpd	%ymm8, %ymm6, %ymm6
	vmovupd	(%rdx, %r13, 8), %ymm9       # v2[j:j+4]
	vmulpd	%ymm5, %ymm9, %ymm9          # u2_i * v2
	vaddpd	%ymm9, %ymm6, %ymm6
	vmovupd	%ymm6, (%rsi, %r13, 8)

	addq	$4, %r13
	subq	$4, %rcx
	jmp	s1_v_loop

s1_v_rem:
	test	%rcx, %rcx
	jz	s1_next_i
	vmovsd	(%rsi, %r13, 8), %xmm6
	vmovsd	(%rcx, %r13, 8), %xmm8
	vmulsd	%xmm2, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	(%rdx, %r13, 8), %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm6, %xmm6
	vmovsd	%xmm6, (%rsi, %r13, 8)
	incq	%r13
	decq	%rcx
	jmp	s1_v_rem

s1_next_i:
	incq	%r12
	cmpq	%rbx, %r12
	jl	s1_loop_i

	# === Step 2: x = x + beta A^T y + z ===
	# x_j = x_j + Sum_i(A[i*n + j] * y_i) + z_j  (times beta for first term)

	vmovsd	88(%rsp), %xmm5      # xmm5 = beta

	xorq	%r12, %r12           # j = 0
s2_loop_j:
	# Compute Sum_i A[i][j] * y_i
	vmovaps	%xmm7, %xmm6         # acc = 0

	xorq	%r13, %r13           # i = 0
	movq	24(%rsp), %r8        # y
	movq	%r12, %rax
	# A[j] is at offset j*8
	leaq	(%rdi, %rax, 8), %rsi

	test	$3, %rsi
	jnz	s2_s_loop

	# Vectorized accumulation
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	movq	%rbx, %rcx
	xorq	%r13, %r13
s2_v_loop:
	cmpq	$8, %rcx
	jl	s2_v_rem

	vmovupd	(%r8, %r13, 8), %ymm12         # y_i:i+4
	vmovupd	32(%r8, %r13, 8), %ymm13       # y_i+4:i+8

	# A[i,j] needs stride n. Gather is needed for correctness here
	# because row length is variable.
	# Fallback to scalar for this loop is safest and correct.
	jmp	s2_s_setup

s2_s_setup:
	xorq	%r13, %r13           # i = 0
s2_s_loop:
	cmpq	%rbx, %r13
	jge	s2_s_done

	# offset = i*n + j
	movq	%r13, %rax
	imulq	%rbx, %rax
	addq	%r12, %rax

	vmovsd	(%rdi, %rax, 8), %xmm6
	vmulsd	(%r8, %r13, 8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2 # accumulate to xmm2? No, use separate acc.
	# Fix accumulator usage
	# XMM2 is overwritten. Let's use S2_S_CORRECT logic below.
	jmp	s2_accumulate

s2_s_done:
	jmp	s2_apply

s2_accumulate:
	# Rewriting S2 loop cleanly
	vmovaps	%xmm7, %xmm2         # acc = 0
	xorq	%r13, %r13
s2_acc_loop:
	cmpq	%rbx, %r13
	jge	s2_acc_done
	movq	%r13, %rax
	imulq	%rbx, %rax
	addq	%r12, %rax
	vmovsd	(%rdi, %rax, 8), %xmm6
	vmulsd	(%r8, %r13, 8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	incq	%r13
	jmp	s2_acc_loop
s2_acc_done:
	jmp	s2_apply

s2_v_rem:
	# unreachable due to s2_s_setup jump

s2_apply:
	# x_j += beta * acc + z_j
	vmulsd	%xmm5, %xmm2, %xmm2      # beta * acc
	vaddsd	(%r14, %r12, 8), %xmm2, %xmm2 # + x_j
	movq	32(%rsp), %r9            # z
	vaddsd	(%r9, %r12, 8), %xmm2, %xmm2 # + z_j
	vmovsd	%xmm2, (%r14, %r12, 8)

	incq	%r12
	cmpq	%rbx, %r12
	jl	s2_loop_j

	# === Step 3: w = w + alpha A x ===
	# w_i += alpha * Sum_j(A[i,j] * x_j)

	vmovsd	80(%rsp), %xmm5       # alpha
	xorq	%r12, %r12            # i = 0
	movq	%rdi, %rsi            # A base

s3_loop_i:
	# Setup row
	movq	%r12, %rax
	imulq	%rbx, %rax
	leaq	(%rdi, %rax, 8), %rsi # row ptr

	vmovaps	%xmm7, %xmm2          # acc = 0

	test	$3, %rsi
	jnz	s3_s_loop

	# Vectorized accumulation
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	movq	%rbx, %rcx
	xorq	%r13, %r13
s3_v_loop:
	cmpq	$4, %rcx
	jl	s3_v_remp1           # scalar remainder (8?) no just 4 then 1
	# Loop 4
	vmovupd	(%rsi, %r13, 8), %ymm10
	vmovupd	(%r14, %r13, 8), %ymm11
	vmulpd	%ymm10, %ymm11, %ymm10
	vaddpd	%ymm10, %ymm8, %ymm8
	addq	$4, %r13
	subq	$4, %rcx
	jmp	s3_v_loop

	# 16-byte aligned scalar remainder? No, just standard scalar.

s3_v_remp1:
	test	%rcx, %rcx
	jz	s3_v_sum

s3_s_remp_loop:
	vmovsd	(%rsi, %r13, 8), %xmm10
	vmulsd	(%r14, %r13, 8), %xmm10, %xmm11
	vaddsd	%xmm11, %xmm2, %xmm2
	incq	%r13
	decq	%rcx
	jmp	s3_s_remp_loop

s3_v_sum:
	# Add vector accumulator ymm8 to xmm2
	vextractf128 $1, %ymm8, %xmm9
	vaddpd	%xmm9, %xmm8, %xmm8
	vhaddpd %xmm8, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2
	jmp	s3_apply

s3_s_loop:
	# Scalar accumulation
	xorq	%r13, %r13
s3_s_loop_int:
	cmpq	%rbx, %r13
	jge	s3_apply
	vmovsd	(%rsi, %r13, 8), %xmm10
	vmulsd	(%r14, %r13, 8), %xmm10, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2
	incq	%r13
	jmp	s3_s_loop_int

s3_apply:
	# w_i += alpha * acc
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	(%r15, %r12, 8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r15, %r12, 8)

	incq	%r12
	cmpq	%rbx, %r12
	jl	s3_loop_i

	vzeroupper
	ret
