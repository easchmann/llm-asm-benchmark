	.text
	.globl atax
	.type atax, @function
	.code 64
	.text
	.p2align 4

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V ABI x86-64:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# tmp = A * x   (length m)
# y   = A^T * tmp   (length n)

atax:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save register arguments
	movq	%rdi, %rbx      # m
	movq	%rsi, %r12      # n
	movq	%rdx, %r13      # A
	movq	%rcx, %r14      # x
	movq	%r8,  %r15      # y
	movq	%r9,  %r11      # tmp (use r11 as a callee-saved substitute? No, r11 is caller-saved. Let's use rbp or another)
	# Actually let's use a local variable approach. Let me restructure.
	# Use r15 for y, r11 for tmp (r11 is caller-saved but we don't care since we're the leaf... actually we pushed some regs)
	# Let me just use local memory or carefully assign.
	# Let's redo register allocation:
	# rbx = m, r12 = n, r13 = A, r14 = x, r15 = y
	# For tmp, I'll use r11 but it's caller-saved. Since I push r15,r14,r13,r12,rbx and rbp, I have rdi,rsi,rdx,rcx,r8,r9 free after saving.
	# Let me just use r9 for tmp and not worry since I won't need other caller-saved regs later. Actually I do use xmm regs.
	# Let me just store tmp pointer in a local variable.

	movq	%r9, -8(%rbp)   # save tmp pointer

	# ---------- Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]  for i in [0, m) ----------
	# tmp[i] = dot(A_row_i, x)
	testq	%rbx, %rbx
	jle	.Ltmp_done

	movq	%rbx, %r10      # i = 0 (use r10)

.Ltmp_loop:
	# Compute dot product of A[i*n .. i*n+n-1] with x[0..n-1]
	movq	%r12, %r10      # j = 0
	movq	%r12, %r11      # count = n
	xorpd	%xmm0, %xmm0   # sum = 0
	xorpd	%xmm1, %xmm1   # sum2 = 0 (for unrolled)

	# We'll do a simple loop over n doubles
	movq	%r13, %r10      # ptr to A row i
	# r10 = &A[i*n]
	mulq	%r12, %r10      # wait, we need i*n. Let me recompute.
	# Actually, let me compute the row pointer properly.
	# We need: row_ptr = A + i*n
	# Let me restructure.

.Ltmp_loop2:
	# i is in %rbx count? No. Let me use a cleaner approach.
	# I'll use a loop variable.
	# Let me restart with cleaner register usage.

.Ltmp_phase:
	movq	$0, %r10          # i = 0

.Ltmp_i_loop:
	cmpq	%rbx, %r10
	jge	.Ltmp_done

	# row_ptr = A + i*n
	movq	%r13, %r11
	imulq	%r12, %r11
	addq	%r10, %r11        # r11 = i (index into... wait, i is count, not offset)
	# r11 = A + i*n. But i is a count (number of rows already done). We need offset = i * n.
	# Let me fix: offset = i * n, where i is %r10.
	movq	%r10, %rax
	mulq	%r12, %rax        # rax = i * n
	addq	%r13, %rax        # rax = A + i*n  (row start)

	# Now compute dot product: sum_{j=0}^{n-1} A[rax + j*8] * x[j*8]
	movq	%r12, %rcx        # j = 0
	xorpd	%xmm0, %xmm0

.Ldot_inner:
	cmpq	%r12, %rcx
	jge	.Ldot_inner_done

	movsd	0(%rax,%rcx,8), %xmm1    # xmm1 = A[i*n + j]
	movsd	0(%r14,%rcx,8), %xmm2    # xmm2 = x[j]
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Ldot_inner

.Ldot_inner_done:
	# xmm0[0] = tmp[i]
	movsd	%xmm0, 0(%r9,%r10,8)
	incq	%r10
	jmp	.Ltmp_i_loop

.Ltmp_done:
	# ---------- Phase 2: y[j] = sum_i A[i*n+j] * tmp[i]  for j in [0, n) ----------
	# y[j] = dot( A[:,j] (as a strided vector), tmp )
	testq	%r12, %r12
	jle	.Ldone

	movq	$0, %r10          # j = 0

.Ly_j_loop:
	cmpq	%r12, %r10
	jge	.Ldone

	# Compute sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	movq	%rbx, %rcx        # i = 0
	xorpd	%xmm0, %xmm0

.Lcol_inner:
	cmpq	%rbx, %rcx
	jge	.Lcol_inner_done

	# A[i*n + j] = A[r10 + i*n]
	# offset = i*n + j
	movq	%rcx, %rax
	mulq	%r12, %rax        # rax = i*n
	addq	%r10, %rax        # rax = i*n + j
	addq	%r13, %rax        # rax = &A[i*n + j]

	movsd	0(%rax), %xmm1
	movsd	0(%r9,%rcx,8), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lcol_inner

.Lcol_inner_done:
	# xmm0[0] = y[j]
	movsd	%xmm0, 0(%r15,%r10,8)
	incq	%r10
	jmp	.Ly_j_loop

.Ldone:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	leave
	ret

	.size atax, .-atax

	.section .note.GNU-stack,"",@progbits
