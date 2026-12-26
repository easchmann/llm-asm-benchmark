	.globl syrk
	.type syrk, @function
	.p2align 4

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V calling convention (x86-64 Linux):
#   %rdi = n
#   %rsi = m
#   %rdx = alpha (64-bit)
#   %rcx = beta (64-bit)
#   %r8  = C
#   %r9  = A

syrk:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbx
	pushq   %r11
	pushq   %r10

	# Save n and m
	movq    %rdi, %rbx      # rbx = n
	movq    %rsi, %r12      # r12 = m

	# Load alpha and beta into SSE registers
	movq    %rdx, %xmm6     # xmm6 = alpha
	movq    %rcx, %xmm7     # xmm7 = beta

	# Pointers
	movq    %r8, %r13       # r13 = C
	movq    %r9, %r14       # r14 = A

	# Outer loop: i from 0 to n-1
	xorl    %eax, %eax      # i = 0

	cmpq    $0, %rbx
	jle     .Ldone

.Louter:
	# i is in %eax
	# First: multiply C[i][0..i] by beta
	# C[i][j] is at C + (i * n + j) * 8
	movslq  %eax, %r11
	imulq   %rbx, %r11      # r11 = i * n
	leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

	# Multiply C[i][0..i] by beta (i+1 elements)
	movl    %eax, %ecx      # ecx = i
	incl    %ecx            # ecx = i + 1

.Lscale_loop:
	movsd   (%r15), %xmm0
	mulsd   %xmm7, %xmm0
	movsd   %xmm0, (%r15)
	addq    $8, %r15
	decl    %ecx
	jne     .Lscale_loop

	# Reset r15 to point to &C[i][0] for the accumulation
	movslq  %eax, %r11
	imulq   %rbx, %r11
	leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

	# Inner loop over k = 0 to m-1
	xorl    %edx, %edx      # k = 0
	testq   %r12, %r12
	jle     .Lk_done

.Lk_loop:
	# Load a_ik = A[i][k]
	# A[i][k] is at A + (i * m + k) * 8
	movslq  %eax, %r11
	imulq   %r12, %r11
	addq    %rdx, %r11
	leaq    (%r14,%r11,8), %r11
	movsd   (%r11), %xmm0     # xmm0 = a_ik

	# For j = 0 to i:
	#   C[i][j] += alpha * a_ik * A[j][k]
	# A[j][k] is at A + (j * m + k) * 8

	movl    %eax, %ecx      # ecx = j, starts at 0
	incl    %ecx            # ecx = i + 1 (number of iterations)

.Lj_loop:
	# Load A[j][k]
	# j = ecx - 1
	subl    $1, %ecx        # ecx = j
	movslq  %ecx, %r10      # r10 = j (as 64-bit)
	imulq   %r12, %r10      # r10 = j * m
	addq    %rdx, %r10      # r10 = j * m + k
	leaq    (%r14,%r10,8), %r10
	movsd   (%r10), %xmm1   # xmm1 = A[j][k]

	# Compute alpha * a_ik * A[j][k]
	# xmm0 = a_ik, xmm1 = A[j][k], xmm6 = alpha
	movsd   %xmm0, %xmm2    # xmm2 = a_ik
	mulsd   %xmm1, %xmm2    # xmm2 = a_ik * A[j][k]
	mulsd   %xmm6, %xmm2    # xmm2 = alpha * a_ik * A[j][k]

	# Add to C[i][j] which is at r15
	movsd   (%r15), %xmm3
	addsd   %xmm2, %xmm3
	movsd   %xmm3, (%r15)

	addq    $8, %r15
	incl    %ecx
	cmpl    %eax, %ecx
	jl      .Lj_loop

	# Next k
	addq    $1, %rdx
	cmpq    %r12, %rdx
	jl      .Lk_loop

.Lk_done:
	# Next i
	incl    %eax
	cmpl    %ebx, %eax
	jl      .Louter

.Ldone:
	popl    %r10
	popl    %r11
	popl    %rbx
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rbp
	ret

	.size syrk, .-syrk
