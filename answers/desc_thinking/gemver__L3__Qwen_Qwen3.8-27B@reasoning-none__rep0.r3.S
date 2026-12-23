	.text
	.globl gemver
	.type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1,
#        const double *v1, const double *u2, const double *v2,
#        double *w, double *x, const double *y, const double *z)
#
# Calling convention (System V AMD64):
#   rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = u1, r9 = v1
#   [rsp+8] = u2, [rsp+16] = v2, [rsp+24] = w, [rsp+32] = x
#   [rsp+40] = y, [rsp+48] = z
#   xmm0 = alpha, xmm1 = beta (also)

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
	subq  $8, %rsp          # keep 16-byte alignment

	# Save parameters
	movq  %rdi, %r12        # r12 = n
	movq  %rcx, %r13        # r13 = A
	movq  %r8,  %r14        # r14 = u1
	movq  %r9,  %r15        # r15 = v1
	movq  8(%rbp), %r10     # r10 = u2
	movq  16(%rbp), %r11    # r11 = v2
	movq  24(%rbp), %r8     # r8  = w
	movq  32(%rbp), %r9     # r9  = x
	movq  40(%rbp), %rbx    # rbx = y
	movq  48(%rbp), %r14    # rbx=y... wait, let me reorganize.

	# Let me redo register assignments cleanly:
	# r12 = n
	# r13 = A
	# r14 = u1
	# r15 = v1
	# r10 = u2
	# r11 = v2
	# r8  = w
	# r9  = x
	# rbx = y
	# r14 already u1... conflict. Let me use:
	# Actually r14 was u1, so let me re-save:
	
	# Clear and redo:
	movq  %rdi, %r12        # r12 = n
	movq  %rcx, %r13        # r13 = A
	movq  %r8,  %r14        # r14 = u1
	movq  %r9,  %r15        # r15 = v1
	movq  8(%rbp), %r10     # r10 = u2
	movq  16(%rbp), %r11    # r11 = v2
	movq  24(%rbp), %r8     # r8  = w
	movq  32(%rbp), %r9     # r9  = x
	movq  40(%rbp), %rbx    # rbx = y
	movq  48(%rbp), %r14    # OVERWRITES r14! Fix:
	
	# z needs a register. Let me use rax for z temporarily, or save to stack.
	# Actually, let me just save z to a local variable on stack, or use another reg.
	# Free regs: rax (used for scratch), rsi (clobbered), rdi (clobbered), rcx (clobbered), rdx (clobbered)
	# Let me save z to stack local.
	leaq  -8(%rbp), %rax    # space for z
	movq  48(%rbp), %rax
	movq  %rax, -16(%rbp)   # z saved at -16(%rbp)
	
	# alpha, beta saved in xmm0, xmm1

	cmpq $0, %r12
	jle  .Ldone

	# === Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===
	# r12 = n, r13 = A, r14 = u1, r15 = v1, r10 = u2, r11 = v2
	movq $0, %rcx           # i
.Louter:
	cmpq %r12, %rcx
	jge  .Lstep2

	# Load u1[i] and u2[i]
	movq %rcx, %rax
	sall $3, %rax
	movsd 0(%r14, %rax, 1), %xmm2    # xmm2 = u1[i]
	movsd 0(%r10, %rax, 1), %xmm3    # xmm3 = u2[i]

	# Row base: A + i*n*8
	movq %rcx, %rax
	imulq %r12, %rax
	sall $3, %rax
	movq %rax, %rdx         # rdx = i*n*8

	movq $0, %r8            # j
.Linner:
	cmpq %r12, %r8
	jge  .Lend_inner

	movq %r8, %rax
	sall $3, %rax           # rax = j*8

	# A[i][j] = *(A + rdx + rax)
	movsd 0(%r13, %rdx, %rax, 1), %xmm4

	# v1[j], v2[j]
	movsd 0(%r15, %rax, 1), %xmm5
	movsd 0(%r11, %rax, 1), %xmm6

	# Compute: u1[i]*v1[j] + u2[i]*v2[j]
	mulsd %xmm5, %xmm2      # xmm2 = u1[i]*v1[j]
	mulsd %xmm6, %xmm3      # xmm3 = u2[i]*v2[j]
	addsd %xmm3, %xmm2      # xmm2 = sum of outer products
	addsd %xmm2, %xmm4      # xmm4 = A[i][j] + sum
	movsd %xmm4, 0(%r13, %rdx, %rax, 1)

	addq $1, %r8
	jmp  .Linner
.Lend_inner:
	addq $1, %rcx
	jmp  .Louter
.Lstep2:

	# === Step 2: x[i] += beta * (A^T * y)[i] + z[i] ===
	# (A^T * y)[i] = sum_j A[j][i] * y[j]
	# r13 = A, rbx = y, r9 = x
	movq  -16(%rbp), %r14   # r14 = z (reload)
	
	movq $0, %rcx           # i
.Lx_loop:
	cmpq %r12, %rcx
	jge  .Lstep3

	# Accumulate sum = 0
	pxor %xmm4, %xmm4
	movq $0, %rdx           # j
.Lx_inner:
	cmpq %r12, %rdx
	jge  .Lx_inner_done

	# A[j][i] = A + j*n + i
	movq %rdx, %rax
	imulq %r12, %rax
	addq %rcx, %rax
	sall $3, %rax
	movsd 0(%r13, %rax, 1), %xmm5   # A[j][i]

	# y[j]
	movq %rdx, %rax
	sall $3, %rax
	movsd 0(%rbx, %rax, 1), %xmm6   # y[j]

	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm4

	addq $1, %rdx
	jmp  .Lx_inner
.Lx_inner_done:
	# xmm4 = (A^T * y)[i]
	# x[i] += beta * xmm4 + z[i]
	movq %rcx, %rax
	sall $3, %rax

	# Load x[i]
	movsd 0(%r9, %rax, 1), %xmm5

	# beta * xmm4
	movsd %xmm1, %xmm6      # load beta into xmm6 to preserve xmm1
	mulsd %xmm4, %xmm6      # xmm6 = beta * sum
	addsd %xmm6, %xmm5      # x[i] + beta*sum

	# Add z[i]
	movsd 0(%r14, %rax, 1), %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 0(%r9, %rax, 1)

	addq $1, %rcx
	jmp  .Lx_loop
.Lstep3:

	# === Step 3: w[i] += alpha * (A * x)[i] ===
	# (A * x)[i] = sum_j A[i][j] * x[j]
	# r13 = A, r9 = x, r8 = w
	movq $0, %rcx           # i
.Lw_loop:
	cmpq %r12, %rcx
	jge  .Ldone

	# Row base: A + i*n*8
	movq %rcx, %rax
	imulq %r12, %rax
	sall $3, %rax
	movq %rax, %rdx         # rdx = i*n*8

	pxor %xmm4, %xmm4
	movq $0, %r15           # j (using r15 as counter, but r15 = v1! Need another)
	# Use rcx for i, let me use r11 as j counter? r11 = v2, freed now? No, v2 no longer needed.
	# Actually v1 and v2 are no longer needed after step 1. Let me use r11 as j.
	movq $0, %r11           # j
.Lw_inner:
	cmpq %r12, %r11
	jge  .Lw_inner_done

	movq %r11, %rax
	sall $3, %rax           # rax = j*8

	# A[i][j]
	movsd 0(%r13, %rdx, %rax, 1), %xmm5

	# x[j]
	movsd 0(%r9, %rax, 1), %xmm6

	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm4

	addq $1, %r11
	jmp  .Lw_inner
.Lw_inner_done:
	# w[i] += alpha * xmm4
	movq %rcx, %rax
	sall $3, %rax

	movsd 0(%r8, %rax, 1), %xmm5    # w[i]
	movsd %xmm0, %xmm6             # load alpha into xmm6
	mulsd %xmm4, %xmm6             # xmm6 = alpha * sum
	addsd %xmm6, %xmm5
	movsd %xmm5, 0(%r8, %rax, 1)

	addq $1, %rcx
	jmp  .Lw_loop
.Ldone:
	leave
	ret
	.size gemver, .-gemver
