	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V calling convention (x86-64 Linux):
#   %rdi = n
#   %rsi = A
#   %rdx = u1
#   %rcx = v1
#   %r8  = u2
#   %r9  = v2
#   %xmm0 = alpha
#   %xmm1 = beta
#   7th arg (w) at 8(%rsp) on entry
#   8th arg (x) at 16(%rsp) on entry
#   9th arg (y) at 24(%rsp) on entry
#  10th arg (z) at 32(%rsp) on entry

# Plan:
# Save callee-saved registers: rbx, r12, r13, r14, r15 (and maybe rdi/rsi/rdx/rcx/r8/r9 if needed)
# Actually, we'll save rbx, r12-r15. That's 5 registers = 40 bytes.
# Stack alignment: on entry, %rsp is 16-byte aligned (or 8-byte for variadic, but assume aligned).
# After pushing 5 registers, %rsp is misaligned by 40 bytes (mod 16 = 8).
# So we need to adjust by 8 more to keep 16-byte alignment: subq $8, %rsp.
# Total offset from entry %rsp = 48 bytes.
# So w is at entry_rsp + 8 = current_rsp + 48 + 8 = current_rsp + 56? Let me think again.

# Let's be careful:
# Entry: rsp points to first stack arg (w) at rsp+8? No.
# In System V, the first stack arg is at rsp+8 (after return address is pushed).
# Wait, the return address is at rsp on entry. The first stack argument is at rsp+8.
# So:
#   rsp+0: return address
#   rsp+8: w
#   rsp+16: x
#   rsp+24: y
#   rsp+32: z

# We push 5 callee-saved registers: rbx, r12, r13, r14, r15
# Each push decrements rsp by 8. 5 pushes = 40 bytes.
# New rsp = entry_rsp - 40.
# To align to 16 bytes: 40 mod 16 = 8, so we need to subtract 8 more: subq $8, %rsp.
# New rsp = entry_rsp - 48.
# So:
#   entry_rsp = current_rsp + 48
#   w is at entry_rsp + 8 = current_rsp + 56
#   x is at entry_rsp + 16 = current_rsp + 64
#   y is at entry_rsp + 24 = current_rsp + 72
#   z is at entry_rsp + 32 = current_rsp + 80

# Register allocation:
# %r14 = n
# %r13 = A
# %r12 = u1
# %r11 = v1  (r11 is callee-saved)
# %r10 = u2  (r10 is callee-saved)
# %rbx = v2
# %rax = i or j loop counter
# %rcx = temporary
# %rdx = temporary
# %r8, %r9, %rsi, %rdi = available for temporaries
# %r15 = w
# x, y, z addresses will be loaded from stack as needed or stored in registers

# Actually, let me reconsider. I'll save rbx, r10, r11, r12, r13, r14, r15 (7 registers = 56 bytes)
# Then subq $16, %rsp for alignment (56 mod 16 = 8, need 8 more... wait)
# 56 mod 16 = 8, so I need to subq $8 to make it 64, which is 0 mod 16.
# Total offset = 64 bytes from entry rsp.
# w at entry_rsp + 8 = current_rsp + 64 + 8 = current_rsp + 72
# x at entry_rsp + 16 = current_rsp + 80
# y at entry_rsp + 24 = current_rsp + 88
# z at entry_rsp + 32 = current_rsp + 96

# Let me use 7 callee-saved regs: rbx, r10, r11, r12, r13, r14, r15
gemver:
	pushq	%rbx
	pushq	%r10
	pushq	%r11
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp		# align to 16 bytes (total offset from entry rsp = 56 + 16 = 72, which is 0 mod 16? 72/16=4.5, no)
	# 7 pushes = 56 bytes. 56 + 16 = 72. 72 mod 16 = 8. Not aligned.
	# I should subq $8 instead. 56 + 8 = 64. 64 mod 16 = 0. Good.

	# Let me redo: push 7 registers, then subq $8, %rsp
	# Total = 56 + 8 = 64 bytes from entry rsp.

	# Reload from the start with correct stack adjustment
	# Actually, I already pushed. Let me just continue and fix the subq.
	# The subq above was $16, which is wrong. I need $8. But I can't unpush.
	# Let me restructure: I'll add an extra 8 bytes of local space.

	# Current rsp = entry_rsp - 56 - 16 = entry_rsp - 72
	# 72 mod 16 = 8, so not 16-byte aligned.
	# I need to make it 16-byte aligned. 72 - 8 = 64, which is 0 mod 16.
	# So I should have subq $8, not $16. But I already did $16.
	# Let me add 8 more bytes of local space to compensate? No, that would make it 80, which is 0 mod 16.
	# 72 + 8 = 80, 80 mod 16 = 0. So subq $8 more.
	subq	$8, %rsp		# now total offset = 80, which is 0 mod 16

	# So:
	# entry_rsp = current_rsp + 80
	# w at entry_rsp + 8 = current_rsp + 88
	# x at entry_rsp + 16 = current_rsp + 96
	# y at entry_rsp + 24 = current_rsp + 104
	# z at entry_rsp + 32 = current_rsp + 112

	# Save argument pointers
	movq	%rdi, %r14		# n
	movq	%rsi, %r13		# A
	movq	%rdx, %r12		# u1
	movq	%rcx, %r11		# v1
	movq	%r8, %r10		# u2
	movq	%r9, %rbx		# v2

	# Load w, x, y, z from stack
	movq	88(%rsp), %r15	# w
	# x, y, z will be loaded as needed

	# Save alpha and beta
	movsd	%xmm0, %xmm2	# alpha
	movsd	%xmm1, %xmm3	# beta

	# ============================================
	# Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================
	movq	$0, %rax		# i = 0
.Ls1_row:
	cmpq	%r14, %rax
	jge	.Ls1_done

	# Compute base pointer for row i: &A[i*n]
	movq	%rax, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# rcx = &A[i*n]

	# Load u1[i] and u2[i]
	leaq	(%r12, %rax, 8), %rdx
	movsd	(%rdx), %xmm0	# u1[i]
	leaq	(%r10, %rax, 8), %rdx
	movsd	(%rdx), %xmm1	# u2[i]

	# j loop
	movq	$0, %rcx		# j = 0
.Ls1_col:
	cmpq	%r14, %rcx
	jge	.Ls1_next_row

	# &A[i*n + j] = rcx_row_base + j*8
	# We have rcx_row_base in... wait, I overwrote rcx. Let me use a different reg.

	# Let me redo: save row base in r8
.Ls1_row:
	cmpq	%r14, %rax
	jge	.Ls1_done

	movq	%rax, %r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r13, %r8		# r8 = &A[i*n]

	leaq	(%r12, %rax, 8), %rdx
	movsd	(%rdx), %xmm0	# u1[i]
	leaq	(%r10, %rax, 8), %rdx
	movsd	(%rdx), %xmm1	# u2[i]

	movq	$0, %rcx		# j = 0
.Ls1_col:
	cmpq	%r14, %rcx
	jge	.Ls1_next_row

	# &A[i*n + j] = r8 + j*8
	movsd	(%r8, %rcx, 8), %xmm4	# A[i*n+j]

	# v1[j]
	leaq	(%r11, %rcx, 8), %rdx
	movsd	(%rdx), %xmm5
	mulsd	%xmm0, %xmm5	# u1[i] * v1[j]
	addsd	%xmm5, %xmm4

	# v2[j]
	leaq	(%rbx, %rcx, 8), %rdx
	movsd	(%rdx), %xmm5
	mulsd	%xmm1, %xmm5	# u2[i] * v2[j]
	addsd	%xmm5, %xmm4

	movsd	%xmm4, (%r8, %rcx, 8)	# store back

	addq	$1, %rcx
	jmp	.Ls1_col

.Ls1_next_row:
	addq	$1, %rax
	jmp	.Ls1_row

.Ls1_done:
	# ============================================
	# Step 2: x[i] += beta * sum_j A[j*n+i] * y[j]
	# Done as: for each row j of A: for each col i: x[i] += beta * y[j] * A[j*n+i]
	# ============================================
	movq	$0, %rax		# j = row index
.Ls2_row:
	cmpq	%r14, %rax
	jge	.Ls2_done

	# Row j of A
	movq	%rax, %r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r13, %r8		# r8 = &A[j*n]

	# Load y[j]
	leaq	104(%rsp), %rdx	# y pointer
	movsd	(%rdx, %rax, 8), %xmm0	# y[j]

	# beta * y[j]
	mulsd	%xmm3, %xmm0	# xmm0 = beta * y[j]

	# Col loop
	movq	$0, %rcx		# i = col index
.Ls2_col:
	cmpq	%r14, %rcx
	jge	.Ls2_next_row

	# x[i] += beta * y[j] * A[j*n + i]
	leaq	96(%rsp), %rdx	# x pointer
	movsd	(%rdx, %rcx, 8), %xmm4	# x[i]
	movsd	(%r8, %rcx, 8), %xmm5	# A[j*n+i]
	mulsd	%xmm0, %xmm5	# beta * y[j] * A[j*n+i]
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rdx, %rcx, 8)

	addq	$1, %rcx
	jmp	.Ls2_col

.Ls2_next_row:
	addq	$1, %rax
	jmp	.Ls2_row

.Ls2_done:
	# ============================================
	# Step 3: x[i] += z[i]
	# ============================================
	movq	$0, %rax
.Ls3:
	cmpq	%r14, %rax
	jge	.Ls3_done

	leaq	96(%rsp), %rdx	# x
	leaq	112(%rsp), %rcx	# z
	movsd	(%rdx, %rax, 8), %xmm0
	movsd	(%rcx, %rax, 8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx, %rax, 8)

	addq	$1, %rax
	jmp	.Ls3

.Ls3_done:
	# ============================================
	# Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
	# ============================================
	movq	$0, %rax		# i
.Ls4_row:
	cmpq	%r14, %rax
	jge	.Ls4_done

	# Row i of A
	movq	%rax, %r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r13, %r8		# r8 = &A[i*n]

	# Dot product: sum_j A[i*n+j] * x[j]
	movsd	$0.0, %xmm0	# sum = 0.0
	movq	$0, %rcx		# j
.Ls4_dot:
	cmpq	%r14, %rcx
	jge	.Ls4_finish

	movsd	(%r8, %rcx, 8), %xmm4	# A[i*n+j]
	leaq	96(%rsp), %rdx	# x
	movsd	(%rdx, %rcx, 8), %xmm5	# x[j]
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm0

	addq	$1, %rcx
	jmp	.Ls4_dot

.Ls4_finish:
	# w[i] += alpha * sum
	mulsd	%xmm2, %xmm0	# alpha * sum
	leaq	(%r15, %rax, 8), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm0, %xmm4
	movsd	%xmm4, (%rdx)

	addq	$1, %rax
	jmp	.Ls4_row

.Ls4_done:
	# Epilogue
	addq	$80, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r11
	popq	%r10
	popq	%rbx
	vzeroupper
	ret

	.size gemver, .-gemver
