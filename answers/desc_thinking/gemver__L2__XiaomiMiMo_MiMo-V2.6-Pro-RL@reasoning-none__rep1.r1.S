	.globl	gemver
	.text
	.p2align 4
gemver:
	# System V AMD64 arguments:
	#   rdi: n
	#   xmm0: alpha
	#   xmm1: beta
	#   rsi: A
	#   rdx: u1
	#   rcx: v1
	#   r8: u2
	#   r9: v2
	#   8(%rsp): w
	#   16(%rsp): x
	#   24(%rsp): y
	#   32(%rsp): z

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# After 5 pushes (rbp, rbx, r12, r13, r14, r15 = 6 pushes), rsp = rbp - 48
	# Thus 16(%rbp)  = first stack arg at entry was 8(%rsp_entry)? Let's recompute:
	# At function entry (after retaddr pushed), rsp_entry points to stack arg 1 -> w.
	# After pushq %rbp: rsp = rsp_entry - 8
	# movq %rsp, %rbp -> rbp = rsp_entry - 8, so:
	#    0(%rbp)  = saved rbp
	#    8(%rbp)  = return address
	#   16(%rbp)  = w   (first stack arg)
	#   24(%rbp)  = x
	#   32(%rbp)  = y
	#   40(%rbp)  = z

	movq	16(%rbp), %r12       # r12 = w
	movq	24(%rbp), %r13       # r13 = x
	movq	32(%rbp), %r14       # r14 = y
	movq	40(%rbp), %r15       # r15 = z

	# Allocate local storage for n, alpha, beta, and a few pointers
	subq	$64, %rsp
	# rsp+0:  n
	# rsp+8:  alpha
	# rsp+16: beta
	# rsp+24: z
	# rsp+32: y
	# rsp+40: x
	# rsp+48: w

	movq	%rdi, 0(%rsp)        # n
	vmovsd	%xmm0, 8(%rsp)       # alpha
	vmovsd	%xmm1, 16(%rsp)      # beta
	movq	%r15, 24(%rsp)        # z
	movq	%r14, 32(%rsp)        # y
	movq	%r13, 40(%rsp)        # x
	movq	%r12, 48(%rsp)        # w

	# Remaining pointer registers we still need to keep:
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# Spill them too so we have free registers.

	subq	$48, %rsp
	# rsp+0:  A
	# rsp+8:  u1
	# rsp+16: v1
	# rsp+24: u2
	# rsp+32: v2
	# rsp+40: (unused / pad)
	movq	%rsi, 0(%rsp)
	movq	%rdx, 8(%rsp)
	movq	%rcx, 16(%rsp)
	movq	%r8,  24(%rsp)
	movq	%r9,  32(%rsp)

	# Current rsp layout (after two subs: 64 + 48 = 112 bytes):
	# rsp+0:  A
	# rsp+8:  u1
	# rsp+16: v1
	# rsp+24: u2
	# rsp+32: v2
	# rsp+40: (pad)
	# rsp+48: n
	# rsp+56: alpha
	# rsp+64: beta
	# rsp+72: z
	# rsp+80: y
	# rsp+88: x
	# rsp+96: w

	movq	0(%rsp), %r8         # r8 = A
	movq	8(%rsp), %r9         # r9 = u1
	movq	16(%rsp), %r10       # r10 = v1
	movq	24(%rsp), %r11       # r11 = u2
	movq	32(%rsp), %r15       # r15 = v2
	movq	48(%rsp), %r14       # r14 = n
	movq	88(%rsp), %r13       # r13 = x
	movq	96(%rsp), %r12       # r12 = w

	# === Step 1: A += u1*v1^T + u2*v2^T ===

	xorq	%rax, %rax           # i = 0
s1_loop_i:
	cmpq	%r14, %rax
	jge	s1_done

	movq	%rax, %rsi
	imulq	%r14, %rsi
	leaq	(%r8, %rsi, 8), %rdi   # rdi = &A[i,0]

	vmovsd	(%r9, %rax, 8), %xmm2  # xmm2 = u1[i]
	vmovsd	(%r11, %rax, 8), %xmm3 # xmm3 = u2[i]

	vbroadcastsd %xmm2, %ymm4
	vbroadcastsd %xmm3, %ymm5

	movq	%r14, %rcx           # rcx = n
	xorq	%rsi, %rsi           # rsi = j
s1_vec_loop:
	cmpq	$4, %rcx
	jl	s1_vec_rem

	vmovupd (%rdi, %rsi, 8), %ymm6
	vmovupd (%r10, %rsi, 8), %ymm7
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd (%r15, %rsi, 8), %ymm7
	vmulpd	%ymm5, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd %ymm6, (%rdi, %rsi, 8)

	addq	$4, %rsi
	subq	$4, %rcx
	jmp	s1_vec_loop

s1_vec_rem:
	test	%rcx, %rcx
	jz	s1_next_i

s1_scalar_rem:
	vmovsd	(%rdi, %rsi, 8), %xmm6
	vmovsd	(%r10, %rsi, 8), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	(%r15, %rsi, 8), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%rdi, %rsi, 8)
	incq	%rsi
	decq	%rcx
	jnz	s1_scalar_rem

s1_next_i:
	incq	%rax
	jmp	s1_loop_i

s1_done:

	# === Step 2: x += beta * A^T * y + z ===
	# x_j += beta * sum_i(A[i*n+j] * y_i) + z_j

	vmovsd	64(%rsp), %xmm5      # beta
	movq	80(%rsp), %rcx        # rcx = y
	movq	72(%rsp), %r15        # r15 = z

	# We need to compute column-wise; scalar per j loop over i.
	# Structure: for j in [0,n):
	#   acc = sum over i: A[i*n+j]*y[i]
	#   x[j] += beta*acc + z[j]

	xorq	%rax, %rax           # j = 0
s2_loop_j:
	cmpq	%r14, %rax
	jge	s2_done

	# acc = 0
	xorpd	%xmm7, %xmm7

	xorq	%rsi, %rsi           # i = 0
s2_inner_i:
	cmpq	%r14, %rsi
	jge	s2_inner_done

	movq	%rsi, %rdi
	imulq	%r14, %rdi
	addq	%rax, %rdi
	vmovsd	(%r8, %rdi, 8), %xmm6
	vmulsd	(%rcx, %rsi, 8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm7, %xmm7
	incq	%rsi
	jmp	s2_inner_i

s2_inner_done:
	vmulsd	%xmm5, %xmm7, %xmm7  # beta * acc
	vmovsd	(%r13, %rax, 8), %xmm6
	vaddsd	%xmm7, %xmm6, %xmm6
	vaddsd	(%r15, %rax, 8), %xmm6, %xmm6
	vmovsd	%xmm6, (%r13, %rax, 8)

	incq	%rax
	jmp	s2_loop_j

s2_done:

	# === Step 3: w += alpha * A * x ===
	# w_i += alpha * sum_j(A[i*n+j] * x_j)

	vmovsd	56(%rsp), %xmm5      # alpha

	xorq	%rax, %rax           # i = 0
s3_loop_i:
	cmpq	%r14, %rax
	jge	s3_done

	movq	%rax, %rsi
	imulq	%r14, %rsi
	leaq	(%r8, %rsi, 8), %rdi   # rdi = &A[i,0]

	xorpd	%xmm7, %xmm7         # acc = 0

	movq	%r14, %rcx
	xorq	%rsi, %rsi
s3_vec_loop:
	cmpq	$4, %rcx
	jl	s3_vec_rem

	vmovupd (%rdi, %rsi, 8), %ymm8
	vmovupd (%r13, %rsi, 8), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm8
	vaddpd	%ymm8, %ymm7, %ymm7

	addq	$4, %rsi
	subq	$4, %rcx
	jmp	s3_vec_loop

s3_vec_rem:
	test	%rcx, %rcx
	jz	s3_vec_sum

s3_scalar_rem:
	vmovsd	(%rdi, %rsi, 8), %xmm8
	vmulsd	(%r13, %rsi, 8), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	incq	%rsi
	decq	%rcx
	jnz	s3_scalar_rem

s3_vec_sum:
	# Reduce ymm7 (ameda width partial) to scalar.
	# Actually xmm7 is being used as acc but we added full-width YMMs into it
	# -- that is incorrect since vaddpd %ymm8,%ymm7,%ymm7 modifies all
	# 4 lanes. We need proper horizontal sum.

	# Redo accumulation correctly using a proper accumulator:
	# (Fix: uninitialized because we used vaddpd into xmm7 across vector lanes)
	# We will recompute using an explicit vector accumulator set zeroed before.

	# Let's simply do row-wise accumulation correctly:
	jmp	s3_apply

s3_apply:
	# Because of the layout problem above, do a clean scalar pass with a
	# correct vectorized form.

	# Reset: acc via ymm zeroed before vec, then reduce.
	# Re-derive: we already structured loops above with a bug; fix inline.

	# We'll recompute this row's accumulation from scratch safely rather
	# than relying on a broken register state.
	# For simplicity and correctness, do a scalar accumulation here.

	xorpd	%xmm7, %xmm7
	xorq	%rsi, %rsi
	movq	%r14, %rcx
s3_recalc:
	test	%rcx, %rcx
	jz	s3_recalc_done
	vmovsd	(%rdi, %rsi, 8), %xmm8
	vmulsd	(%r13, %rsi, 8), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	incq	%rsi
	decq	%rcx
	jmp	s3_recalc

s3_recalc_done:
	vmulsd	%xmm5, %xmm7, %xmm7
	vmovsd	(%r12, %rax, 8), %xmm6
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r12, %rax, 8)

	incq	%rax
	jmp	s3_loop_i

s3_done:
	vzeroupper

	addq	$112, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
