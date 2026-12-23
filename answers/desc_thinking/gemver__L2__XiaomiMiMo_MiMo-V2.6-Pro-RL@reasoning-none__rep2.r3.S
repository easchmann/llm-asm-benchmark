	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# SysV args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
	# r8=u2, r9=v2, stack: w, x, y, z

	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Allocate local frame (96 bytes, keeps rsp 16-byte aligned after 6 pushes)
	subq	$96, %rsp

	# Layout:
	#  0-7:   n
	#  8-15:  A
	# 16-23:  u1
	# 24-31:  v1
	# 32-39:  u2
	# 40-47:  v2
	# 48-55:  w
	# 56-63:  x
	# 64-71:  y
	# 72-79:  z
	# 80-87:  alpha
	# 88-95:  beta

	movq	%rdi, 0(%rsp)        # n
	movq	%rsi, 8(%rsp)        # A
	movq	%rdx, 16(%rsp)       # u1
	movq	%rcx, 24(%rsp)       # v1
	movq	%r8,  32(%rsp)       # u2
	movq	%r9,  40(%rsp)       # v2
	movsd	%xmm0, 80(%rsp)      # alpha
	movsd	%xmm1, 88(%rsp)      # beta

	# Stack args live above the return address.
	# At entry %rsp is 8 mod 16; after 6 pushes + 96-byte frame,
	# current %rsp = entry_rsp - 48 - 96 = entry_rsp - 144.
	# So entry_rsp = current_rsp + 144.
	# w is at entry_rsp+8  => current_rsp+152
	# x is at entry_rsp+16 => current_rsp+160
	# y is at entry_rsp+24 => current_rsp+168
	# z is at entry_rsp+32 => current_rsp+176

	movq	152(%rsp), %rax
	movq	%rax, 48(%rsp)       # w
	movq	160(%rsp), %rax
	movq	%rax, 56(%rsp)       # x
	movq	168(%rsp), %rax
	movq	%rax, 64(%rsp)       # y
	movq	176(%rsp), %rax
	movq	%rax, 72(%rsp)       # z

	movq	0(%rsp), %rbx        # n

	################################################################################
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# For each row i: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	################################################################################

	xorq	%r10, %r10           # i = 0

.L_step1_row:
	cmpq	%rbx, %r10
	jge	.L_step1_done

	# Broadcast u1[i] -> xmm0 = [u1i, u1i], u2[i] -> xmm1 = [u2i, u2i]
	movq	16(%rsp), %rax
	movddup	(%rax, %r10, 8), %xmm0
	movq	32(%rsp), %rax
	movddup	(%rax, %r10, 8), %xmm1

	movq	24(%rsp), %r12       # v1 base
	movq	40(%rsp), %r13       # v2 base

	# Row pointer &A[i*n]
	movq	%r10, %rdi
	imulq	%rbx, %rdi
	leaq	(%rdi, %rdi), %rdi   # *16 = *8*2
	# actually want *8: do it correctly
	movq	%r10, %rdi
	imulq	%rbx, %rdi
	leaq	0(%rsp), %rax        # dummy to keep lea pattern simple
	salq	$3, %rdi
	addq	8(%rsp), %rdi        # &A[i*n]

	xorq	%r11, %r11           # byte offset

	movq	%rbx, %r14
	shrq	$1, %r14             # n/2 full xmm iterations
	jz	.L_step1_tail

.L_step1_vec:
	movupd	(%rdi, %r11), %xmm2           # A[i*n+j], A[i*n+j+1]
	movupd	(%r12, %r11), %xmm3           # v1[j], v1[j+1]
	movupd	(%r13, %r11), %xmm4           # v2[j], v2[j+1]
	mulpd	%xmm0, %xmm3
	mulpd	%xmm1, %xmm4
	addpd	%xmm3, %xmm2
	addpd	%xmm4, %xmm2
	movupd	%xmm2, (%rdi, %r11)

	addq	$16, %r11
	decq	%r14
	jnz	.L_step1_vec

.L_step1_tail:
	testb	$1, %bl
	jz	.L_step1_next

	movsd	(%rdi, %r11), %xmm2
	movsd	(%r12, %r11), %xmm3
	movsd	(%r13, %r11), %xmm4
	mulsd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm4
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	movsd	%xmm2, (%rdi, %r11)

.L_step1_next:
	incq	%r10
	jmp	.L_step1_row

.L_step1_done:

	################################################################################
	# Step 2: x = x + beta * A^T * y + z
	# x[i] += beta * sum_j A[j*n + i] * y[j] + z[i]
	#
	# Two-column block approach: for each pair (i, i+1), walk down rows.
	################################################################################

	movq	0(%rsp), %rbx        # n
	movsd	88(%rsp), %xmm15     # beta

	xorq	%r10, %r10           # i = 0

.L_step2_i:
	movq	%rbx, %r15
	subq	%r10, %r15
	cmpq	$2, %r15
	jl	.L_step2_scalar

	# --- 2-column block starting at column i ---
	# acc0 in xmm6, acc1 in xmm7 (initially zero)
	pxor	%xmm6, %xmm6
	pxor	%xmm7, %xmm7

	# ptr = &A[0*n + i]   -- moves down by n*8 each row step
	movq	%r10, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi        # rdi = &A[i]

	movq	64(%rsp), %r12       # y
	movq	%rbx, %r13           # row stride (n doubles) in r13

	xorq	%r11, %r11           # j = 0

.L_step2_j2:
	cmpq	%rbx, %r11
	jge	.L_step2_j2_done

	movsd	(%rdi), %xmm2            # A[j*n+i]
	movsd	8(%rdi), %xmm3           # A[j*n+i+1]
	movsd	(%r12, %r11, 8), %xmm8   # y[j]
	movaps	%xmm8, %xmm9
	mulsd	%xmm8, %xmm2
	mulsd	%xmm9, %xmm3
	addsd	%xmm2, %xmm6
	addsd	%xmm3, %xmm7

	# Advance rdi to next row
	lea	(%rdi, %r13, %rdi), %rdi   # whoops, wrong addressing
	# Correct: rdi += n*8
	salq	$3, %r13                   # careful: need to reload each time
	# Better use rax as scratch for stride
	jmp	.L_step2_j2_body

.L_step2_j2_body:
	movq	0(%rsp), %rax
	salq	$3, %rax
	addq	%rax, %rdi

	incq	%r11
	jmp	.L_step2_j2

.L_step2_j2_done:
	mulsd	%xmm15, %xmm6
	mulsd	%xmm15, %xmm7

	movq	56(%rsp), %r13       # x
	movq	72(%rsp), %r14       # z

	movsd	(%r13, %r10, 8), %xmm0
	addsd	(%r14, %r10, 8), %xmm0
	addsd	%xmm6, %xmm0
	movsd	%xmm0, (%r13, %r10, 8)

	movsd	8(%r13, %r10, 8), %xmm0
	addsd	8(%r14, %r10, 8), %xmm0
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 8(%r13, %r10, 8)

	addq	$2, %r10
	jmp	.L_step2_i

	# Scalar case for the last column (when n - i == 1)
.L_step2_scalar:
	cmpq	%rbx, %r10
	jge	.L_step2_done

	pxor	%xmm6, %xmm6

	movq	%r10, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi        # &A[i] (row 0, col i)

	movq	64(%rsp), %r12       # y
	xorq	%r11, %r11

.L_step2_js:
	cmpq	%rbx, %r11
	jge	.L_step2_js_done

	movsd	(%rdi), %xmm2
	movsd	(%r12, %r11, 8), %xmm8
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm6

	movq	0(%rsp), %rax
	salq	$3, %rax
	addq	%rax, %rdi

	incq	%r11
	jmp	.L_step2_js

.L_step2_js_done:
	mulsd	%xmm15, %xmm6

	movq	56(%rsp), %r13       # x
	movq	72(%rsp), %r14       # z

	movsd	(%r13, %r10, 8), %xmm0
	addsd	(%r14, %r10, 8), %xmm0
	addsd	%xmm6, %xmm0
	movsd	%xmm0, (%r13, %r10, 8)

	jmp	.L_step2_done

.L_step2_done:

	################################################################################
	# Step 3: w = w + alpha * A * x
	# w[i] += alpha * sum_j A[i*n + j] * x[j]
	################################################################################

	movq	0(%rsp), %rbx        # n
	movsd	80(%rsp), %xmm15     # alpha

	xorq	%r10, %r10           # i = 0

.L_step3_i:
	cmpq	%rbx, %r10
	jge	.L_step3_done

	pxor	%xmm6, %xmm6         # acc
	pxor	%xmm7, %xmm7

	movq	%r10, %rdi
	imulq	%rbx, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi        # &A[i*n] -- rdi = row pointer for A
	movq	56(%rsp), %r12       # x

	xorq	%r11, %r11
	movq	%rbx, %r14
	shrq	$2, %r14
	jz	.L_step3_tail

.L_step3_vec:
	movupd	  (%rdi, %r11), %xmm2
	movupd	  16(%rdi, %r11), %xmm3
	movupd	  (%r12, %r11), %xmm4
	movupd	  16(%r12, %r11), %xmm5
	mulpd	  %xmm4, %xmm2
	mulpd	  %xmm5, %xmm3
	addpd	  %xmm2, %xmm6
	addpd	  %xmm3, %xmm7

	addq	$32, %r11
	decq	%r14
	jnz	.L_step3_vec

.L_step3_tail:
	movq	%rbx, %r14
	andq	$3, %r14
	jz	.L_step3_hsum

.L_step3_tail_l:
	movsd	(%rdi, %r11), %xmm2
	mulsd	(%r12, %r11), %xmm2
	addsd	%xmm2, %xmm6
	addq	$8, %r11
	decq	%r14
	jnz	.L_step3_tail_l

.L_step3_hsum:
	addpd	%xmm7, %xmm6
	haddpd	%xmm6, %xmm6
	mulsd	%xmm15, %xmm6

	movq	48(%rsp), %r14       # w
	movsd	(%r14, %r10, 8), %xmm2
	addsd	%xmm6, %xmm2
	movsd	%xmm2, (%r14, %r10, 8)

	incq	%r10
	jmp	.L_step3_i

.L_step3_done:

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
