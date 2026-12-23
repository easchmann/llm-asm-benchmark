	.text
	.globl bicg
	.type bicg, @function

bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V x86-64 calling convention:
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A
	#   %rcx = s
	#   %r8  = q
	#   %r9  = p
	#   (%rsp+8) = r

	# Save callee-saved registers we'll use
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11

	# Set up registers
	movq    %rdi, %r12      # m
	movq    %rsi, %r13      # n
	movq    %rdx, %r14      # A
	movq    %rcx, %r15      # s
	movq    %r8,  %rbx      # q
	movq    %r9,  %r10      # p
	movq    8(%rsp), %r11   # r

	# Compute s = A^T r
	# s[j] = sum_i A[i*m + j] * r[i]
	# For j from 0 to m-1:
	movq    $0, %rcx        # j
.Ls_outer:
	cmpq    %r12, %rcx
	jge     .Ls_outer_done

	# Inner loop over i (0 to n-1)
	movq    $0, %rdi        # i
	xorpd   %xmm0, %xmm0   # s[j] accumulator (start at 0)
.Ls_inner:
	cmpq    %r13, %rdi
	jge     .Ls_inner_done

	# A[i*m + j] = A + (i*m + j) * 8
	# r[i] = r + i*8
	# Load A[i*m+j]
	movq    %rdi, %rax
	imulq   %r12, %rax      # rax = i * m
	addq    %rcx, %rax      # rax = i * m + j
	movsd   0(%r14,%rax,8), %xmm1  # A[i*m+j]

	# r[i]
	movsd   0(%r11,%rdi,8), %xmm2   # r[i]

	mulsd   %xmm2, %xmm1
	addsd   %xmm1, %xmm0

	incq    %rdi
	jmp     .Ls_inner
.Ls_inner_done:

	# Store s[j]
	movsd   %xmm0, 0(%r15,%rcx,8)

	incq    %rcx
	jmp     .Ls_outer
.Ls_outer_done:

	# Now compute q = A p
	# q[i] = sum_j A[i*m + j] * p[j]
	# For i from 0 to n-1:
	movq    $0, %rcx        # i
.Lq_outer:
	cmpq    %r13, %rcx
	jge     .Lq_outer_done

	movq    $0, %rdi        # j
	xorpd   %xmm0, %xmm0   # q[i] accumulator
.Lq_inner:
	cmpq    %r12, %rdi
	jge     .Lq_inner_done

	# A[i*m + j]
	movq    %rcx, %rax      # rax = i
	imulq   %r12, %rax      # rax = i * m
	addq    %rdi, %rax      # rax = i * m + j
	movsd   0(%r14,%rax,8), %xmm1  # A[i*m+j]

	# p[j]
	movsd   0(%r10,%rdi,8), %xmm2   # p[j]

	mulsd   %xmm2, %xmm1
	addsd   %xmm1, %xmm0

	incq    %rdi
	jmp     .Lq_inner
.Lq_inner_done:

	# Store q[i]
	movsd   %xmm0, 0(%rbx,%rcx,8)

	incq    %rcx
	jmp     .Lq_outer
.Lq_outer_done:

	# Epilogue - restore all pushed registers in reverse order
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
