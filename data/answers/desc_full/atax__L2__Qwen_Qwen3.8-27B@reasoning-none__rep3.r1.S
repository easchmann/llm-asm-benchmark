	.text
	.globl atax
	.type atax, @function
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
	pushq	%r10
	pushq	%r11

	# Save register arguments
	movq	%rdi, %rbx      # m
	movq	%rsi, %r12      # n
	movq	%rdx, %r13      # A
	movq	%rcx, %r14      # x
	movq	%r8,  %r15      # y
	movq	%r9,  %r11      # tmp

	# ---------- Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]  for i in [0, m) ----------
	testq	%rbx, %rbx
	jle	.Ltmp_done

	movq	$0, %r10        # i = 0

.Ltmp_i_loop:
	cmpq	%rbx, %r10
	jge	.Ltmp_done

	# row_ptr = A + i*n (in bytes: i * n * 8)
	movq	%r10, %rax
	imulq	%r12, %rax
	salq	$3, %rax        # multiply by 8
	addq	%r13, %rax      # rax = &A[i*n]

	# Compute dot product: sum_{j=0}^{n-1} A[rax + j*8] * x[j*8]
	movq	$0, %rcx        # j = 0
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
	movsd	%xmm0, 0(%r11,%r10,8)
	incq	%r10
	jmp	.Ltmp_i_loop

.Ltmp_done:
	# ---------- Phase 2: y[j] = sum_i A[i*n+j] * tmp[i]  for j in [0, n) ----------
	testq	%r12, %r12
	jle	.Ldone

	movq	$0, %r10        # j = 0

.Ly_j_loop:
	cmpq	%r12, %r10
	jge	.Ldone

	# Compute sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	movq	$0, %rcx        # i = 0
	xorpd	%xmm0, %xmm0

.Lcol_inner:
	cmpq	%rbx, %rcx
	jge	.Lcol_inner_done

	# A[i*n + j] = A[(i*n + j)*8]
	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r10, %rax
	salq	$3, %rax        # multiply by 8
	addq	%r13, %rax      # rax = &A[i*n + j]

	movsd	0(%rax), %xmm1
	movsd	0(%r11,%rcx,8), %xmm2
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
	popq	%r11
	popq	%r10
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	leave
	ret

	.size atax, .-atax

	.section .note.GNU-stack,"",@progbits
