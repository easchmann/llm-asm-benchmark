	.text
	.globl gemver
	.type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1,
#        const double *v1, const double *u2, const double *v2,
#        double *w, double *x, const double *y, const double *z)

gemver:
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %rax
	subq  $16, %rsp        # align stack / extra space

	# Save inputs
	movq  %rdi, %r12      # r12 = n
	movq  %rsi, %r13      # r13 = A
	movq  %rdx, %r14      # r14 = u1
	movq  %rcx, %r15      # r15 = v1
	movq  %r8,  %r10      # r10 = u2
	movq  %r9,  %r11      # r11 = v2
	movq  16(%rbp), %rax   # w
	movq  %rax, 24(%rbp)
	movq  24(%rbp), %rax   # x
	movq  %rax, 32(%rbp)
	movq  32(%rbp), %rax   # y
	movq  %rax, 40(%rbp)
	movq  40(%rbp), %rax   # z
	movq  %rax, 48(%rbp)
	movsd %xmm0, 56(%rbp)  # alpha
	movsd %xmm1, 64(%rbp)  # beta

	cmpq $0, %r12
	jle  .Ldone

	# === Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===
	movq $0, %rcx          # i
.Louter:
	cmpq %r12, %rcx
	jge  .Lstep2

	# u1[i] -> xmm2, u2[i] -> xmm3
	movq %rcx, %rax
	sall $3, %rax
	movsd 0(%r14, %rax, 1), %xmm2
	movsd 0(%r10, %rax, 1), %xmm3

	# Row base: &A[i*n]
	movq %rcx, %rax
	imulq %r12, %rax
	sall $3, %rax
	movq %rax, %rdx        # rdx = i*n*8

	movq $0, %r8           # j
.Linner:
	cmpq %r12, %r8
	jge  .Lend_inner

	movq %r8, %rax
	sall $3, %rax          # rax = j*8

	# A[i][j] at A + rdx + rax
	movsd 0(%r13, %rdx, %rax, 1), %xmm4
	# v1[j] at v1 + rax
	movsd 0(%r15, %rax, 1), %xmm5
	# v2[j] at v2 + rax
	movsd 0(%r11, %rax, 1), %xmm6

	# compute u1[i]*v1[j] + u2[i]*v2[j]
	mulsd %xmm5, %xmm2     # xmm2 = u1[i]*v1[j]
	mulsd %xmm6, %xmm3     # xmm3 = u2[i]*v2[j]
	addsd %xmm3, %xmm2     # xmm2 = sum
	addsd %xmm2, %xmm4     # xmm4 = A[i][j] + sum
	movsd %xmm4, 0(%r13, %rdx, %rax, 1)

	addq $1, %r8
	jmp  .Linner
.Lend_inner:
	addq $1, %rcx
	jmp  .Louter
.Lstep2:

	# === Step 2: x[i] += beta * (A^T * y)[i] + z[i] ===
	# (A^T * y)[i] = sum_j A[j][i] * y[j]
	movsd 64(%rbp), %xmm1   # beta
	movq  24(%rbp), %r8     # w
	movq  32(%rbp), %r9     # x
	movq  40(%rbp), %r10    # y -- wait, r10 is u2! Conflict.
	# I need to be more careful. Let me use different regs.
	# Available general regs: rax, rdx, rcx, rbx, rsi, rdi, rbp, rsp
	# And r8-r15 are used for pointers.
	# Let me reload pointers from saved locations.
	movq  24(%rbp), %r8     # r8 = x
	movq  40(%rbp), %r9     # r9 = y
	movq  48(%rbp), %rbx    # rbx = z
	movq  32(%rbp), %r10    # r10 = w (temp, will use for w later)
	
	movq $0, %rcx          # i
.Lx_loop:
	cmpq %r12, %rcx
	jge  .Lstep3

	# sum_j A[j][i] * y[j]
	movq $0, %rdx          # j
	pxor %xmm4, %xmm4      # accumulator
.Lx_inner:
	cmpq %r12, %rdx
	jge  .Lx_inner_done

	# A[j][i] = A[j*n + i]
	movq %rdx, %rax
	imulq %r12, %rax
	addq %rcx, %rax
	sall $3, %rax
	movsd 0(%r13, %rax, 1), %xmm5   # A[j][i]

	# y[j]
	movq %rdx, %rax
	sall $3, %rax
	movsd 0(%r9, %rax, 1), %xmm6    # y[j]

	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm4

	addq $1, %rdx
	jmp  .Lx_inner
.Lx_inner_done:
	# xmm4 = sum
	# x[i] += beta * sum + z[i]
	movq %rcx, %rax
	sall $3, %rax
	movsd 0(%r8, %rax, 1), %xmm5   # x[i]
	mulsd %xmm4, %xmm1            # xmm1 = beta * sum  -- WAIT, xmm1 is beta!
	# I need to save beta or use a different register.
	# Let me use xmm0 for alpha (still saved), xmm1 for beta.
	# Actually xmm1 was loaded with beta. But I just multiplied xmm4 by xmm1, clobbering it.
	# Let me reload beta each time or save it.
	# For simplicity, reload from stack.
	movsd 64(%rbp), %xmm1         # reload beta
	mulsd %xmm4, %xmm1            # xmm1 = beta * sum
	addsd %xmm1, %xmm5            # x[i] + beta*sum
	# add z[i]
	movsd 0(%rbx, %rax, 1), %xmm1  # z[i]
	addsd %xmm1, %xmm5
	movsd %xmm5, 0(%r8, %rax, 1)

	addq $1, %rcx
	jmp  .Lx_loop
.Lstep3:

	# === Step 3: w[i] += alpha * (A * x)[i] ===
	# (A * x)[i] = sum_j A[i][j] * x[j]
	movsd 56(%rbp), %xmm0   # alpha
	movq  32(%rbp), %r11    # r11 = w -- wait, r11 is v2!
	# Let me use a different register. Use r10 for w (r10 was freed? No, r10 = u2)
	# All my pointer regs are in use. Let me just use rax for the w pointer temporarily.
	# Actually, let me reload w pointer into a free register.
	# Free regs: rax, rdx, rcx, rbx (used for z), rsi, rdi
	# Let me use rdi for w.
	movq  32(%rbp), %rdi    # rdi = w

	movq $0, %rcx          # i
.Lw_loop:
	cmpq %r12, %rcx
	jge  .Ldone

	# Row i base
	movq %rcx, %rax
	imulq %r12, %rax
	sall $3, %rax
	movq %rax, %rdx        # rdx = i*n*8

	pxor %xmm4, %xmm4      # accumulator
	movq $0, %r8           # j
.Lw_inner:
	cmpq %r12, %r8
	jge  .Lw_inner_done

	movq %r8, %rax
	sall $3, %rax          # rax = j*8

	# A[i][j] at A + rdx + rax
	movsd 0(%r13, %rdx, %rax, 1), %xmm5
	# x[j] at x + rax
	movq 32(%rbp), %rbx     # reload x pointer -- but rbx was z!
	# I need x pointer. Let me save it properly.
	# This is getting complicated. Let me just reload from stack.
	movq  24(%rbp), %rbx    # rbx = x (temp)
	movsd 0(%rbx, %rax, 1), %xmm6

	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm4

	addq $1, %r8
	jmp  .Lw_inner
.Lw_inner_done:
	# w[i] += alpha * xmm4
	movq %rcx, %rax
	sall $3, %rax
	movsd 0(%rdi, %rax, 1), %xmm5   # w[i]
	mulsd %xmm4, %xmm0             # xmm0 = alpha * sum -- clobbers alpha!
	# Reload alpha if needed, but we only use it once per i, so it's fine if we reload.
	# Actually we need alpha for each i, so we should save it.
	# Let me just use a different xmm.
	movsd 56(%rbp), %xmm1         # reload alpha into xmm1
	mulsd %xmm4, %xmm1            # xmm1 = alpha * sum
	addsd %xmm1, %xmm5
	movsd %xmm5, 0(%rdi, %rax, 1)

	addq $1, %rcx
	jmp  .Lw_loop
.Ldone:
	leave
	ret
	.size gemver, .-gemver
