	.text
	.globl cholesky
	.type cholesky, @function

cholesky:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rdi, %r14        # r14 = n
	movq    %rsi, %r12        # r12 = A

	# Quick check: if n <= 0, return 0 (though spec says n >= 1)
	cmpq    $0, %r14
	jle     .Lreturn_zero

	xorl    %ecx, %ecx        # j = 0

.Louter_j:
	# r14 = n, r12 = A, ecx = j
	# d = A[j*n + j]
	movq    %rcx, %rax
	imulq   %r14, %rax        # rax = j * n
	addq    %rcx, %rax        # rax = j * n + j
	leaq    (%r12, %rax, 8), %rax
	movsd   (%rax), %xmm0     # xmm0 = d = A[j*n+j]

	# row_j = &A[j*n]
	movq    %rcx, %rax
	imulq   %r14, %rax        # rax = j * n
	leaq    (%r12, %rax, 8), %rax
	movq    %rax, %r13        # r13 = &A[j*n + 0]

	# Sum: for k = 0; k < j; k++: d -= A[j*n+k]^2
	xorl    %edi, %edi        # k = 0
	cmpl    %ecx, %edi
	jge     .Lskip_sum_j

.Lsum_j:
	leaq    (%r13, %rdi, 8), %rax
	movsd   (%rax), %xmm1     # A[j*n+k]
	mulsd   %xmm1, %xmm1      # square it
	subsd   %xmm1, %xmm0      # d -= square
	incl    %edi
	cmpl    %ecx, %edi
	jl      .Lsum_j

.Lskip_sum_j:
	# if (!(d > 0.0)) return j + 1
	# Check if d is NaN: compare d with itself using unordered comparison
	movapd  %xmm0, %xmm1
	ucomisd %xmm0, %xmm1      # unordered compare: if either is NaN, CF=1, ZF=1, PF=1
	jbe     .Lreturn_j_plus_1 # CF=1 or ZF=1 (unordered) -> return j+1

	# Check if d <= 0.0
	# Load 0.0 into xmm1
	xorpd   %xmm1, %xmm1      # xmm1 = 0.0
	ucomisd %xmm1, %xmm0      # compare d with 0.0
	# If d < 0.0: CF=1
	# If d == 0.0: ZF=1
	# If d > 0.0: CF=0, ZF=0
	jbe     .Lreturn_j_plus_1 # d <= 0.0 -> return j+1

	# d > 0.0, continue
	# d = sqrt(d)
	sqrtsd  %xmm0, %xmm0      # xmm0 = sqrt(d)

	# Store A[j*n+j] = d
	leaq    (%r13, %rcx, 8), %rax
	movsd   %xmm0, (%rax)

	# Save d for division
	movapd  %xmm0, %xmm1      # xmm1 = d (for division)

	# Inner loop: for i = j+1; i < n; i++
	movq    %rcx, %rdx
	addq    $1, %rdx          # i = j + 1
	cmpq    %r14, %rdx
	jge     .Lnext_j

.Linner_i:
	# r14 = n, r12 = A, r13 = &A[j*n], ecx = j, rdx = i
	# row_i = &A[i*n]
	movq    %rdx, %rax
	imulq   %r14, %rax        # rax = i * n
	leaq    (%r12, %rax, 8), %rax
	movq    %rax, %r15        # r15 = &A[i*n + 0]

	# s = A[i*n + j]
	leaq    (%r15, %rcx, 8), %rax
	movsd   (%rax), %xmm2     # xmm2 = s = A[i*n+j]

	# Sum: for k = 0; k < j; k++: s -= A[i*n+k] * A[j*n+k]
	xorl    %edi, %edi        # k = 0
	cmpl    %ecx, %edi
	jge     .Lskip_sum_i

.Lsum_i:
	# A[i*n + k]
	leaq    (%r15, %rdi, 8), %rax
	movsd   (%rax), %xmm3
	# A[j*n + k]
	leaq    (%r13, %rdi, 8), %rax
	movsd   (%rax), %xmm4
	mulsd   %xmm4, %xmm3      # A[i*n+k] * A[j*n+k]
	subsd   %xmm3, %xmm2      # s -= product
	incl    %edi
	cmpl    %ecx, %edi
	jl      .Lsum_i

.Lskip_sum_i:
	# A[i*n + j] = s / d
	divsd   %xmm1, %xmm2      # xmm2 = s / d
	leaq    (%r15, %rcx, 8), %rax
	movsd   %xmm2, (%rax)

	# Next i
	incl    %rdx
	cmpq    %r14, %rdx
	jl      .Linner_i

.Lnext_j:
	# Next j
	incl    %ecx
	cmpl    %ecx, %eax  # This is wrong, let me fix
	# Actually compare j with n
	movq    %rcx, %rax
	cmpq    %r14, %rax
	jl      .Louter_j

	# Return 0
.Lreturn_zero:
	xorl    %eax, %eax
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

.Lreturn_j_plus_1:
	# Return j + 1 (j is in ecx)
	incl    %ecx
	movq    %rcx, %rax
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size cholesky, .-cholesky
