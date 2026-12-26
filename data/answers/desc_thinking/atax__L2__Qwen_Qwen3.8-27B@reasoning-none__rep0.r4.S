	.text
	.globl atax
	.type atax, @function
	.p2align 4

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 calling convention:
#   rdi = m
#   rsi = n
#   rdx = A   (m x n, row-major)
#   rcx = x   (n doubles)
#   r8  = y   (n doubles, output)
#   r9  = tmp (m doubles, scratch)

	# Save callee-saved registers we use: rbx, r12, r13, r14, r15

atax:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	movq    %rdi, %r12      # r12 = m
	movq    %rsi, %r13      # r13 = n
	movq    %rdx, %r14      # r14 = A
	movq    %rcx, %r15      # r15 = x
	movq    %r8, %rbx       # rbx = y
	movq    %r9, %rbp       # rbp = tmp

	# ------------------------------------------------------------------
	# Step 1: tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j], for i=0..m-1
	# ------------------------------------------------------------------

	movq    $0, %rax        # i = 0 (row index)

L_row_start:
	cmpq    %r12, %rax      # if i >= m, done
	jge     L_step1_done

	# Compute dot product of row i with x
	pxor    %xmm0, %xmm0

	# rdx = &A[i*n]
	movq    %rax, %rcx
	imulq   %r13, %rcx
	shlq    $3, %rcx
	leaq    (%r14, %rcx), %rdx    # rdx = &A[i*n]

	movq    %r15, %r8       # r8 = x (base pointer for inner loop)
	movq    %r13, %rsi      # rsi = n (remaining elements)

L_inner_vec:
	cmpq    $4, %rsi
	jl      L_inner_tail

	# Load 4 doubles from A row
	movlpd  (%rdx), %xmm1
	movlpd  16(%rdx), %xmm2

	# Load 4 doubles from x
	movlpd  (%r8), %xmm3
	movlpd  16(%r8), %xmm4

	# Multiply
	mulpd   %xmm3, %xmm1
	mulpd   %xmm4, %xmm2

	# Add to accumulator
	addpd   %xmm1, %xmm0
	addpd   %xmm2, %xmm0

	# Advance pointers
	addq    $32, %rdx
	addq    $32, %r8
	subq    $4, %rsi
	jmp     L_inner_vec

L_inner_tail:
	cmpq    $0, %rsi
	je      L_inner_done

L_tail_scalar:
	cmpq    $0, %rsi
	je      L_inner_done

	movapd  (%rdx), %xmm1
	movapd  (%r8), %xmm2
	mulpd   %xmm2, %xmm1
	addpd   %xmm1, %xmm0

	addq    $8, %rdx
	addq    $8, %r8
	subq    $1, %rsi
	jmp     L_tail_scalar

L_inner_done:
	# Horizontal add: xmm0 has [sum_lo, sum_hi]
	movapd  %xmm0, %xmm1
	shufpd  $0x1, %xmm1, %xmm1   # xmm1 = [sum_hi, sum_hi]
	addpd   %xmm1, %xmm0          # xmm0 = [sum_lo+sum_hi, sum_hi+sum_hi]

	# Store tmp[i] = low double of xmm0
	# rax holds i
	movq    %rax, %rcx
	shlq    $3, %rcx
	leaq    (%rbp, %rcx), %rcx
	movlpd  %xmm0, (%rcx)

	incl    %rax
	jmp     L_row_start

L_step1_done:
	# ------------------------------------------------------------------
	# Step 2: y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i], for j=0..n-1
	# ------------------------------------------------------------------

	movq    $0, %rax        # j = 0

L_col_start:
	cmpq    %r13, %rax
	jge     L_step2_done

	pxor    %xmm0, %xmm0

	movq    $0, %rcx        # i = 0

L_col_inner:
	cmpq    %r12, %rcx      # if i >= m, done
	jge     L_col_inner_done

	# Load A[i*n + j]
	# A[i*n + j] is at r14 + (i*n + j)*8
	movq    %rcx, %r8
	imulq   %r13, %r8       # r8 = i * n
	addq    %rax, %r8       # r8 = i*n + j
	shlq    $3, %r8         # r8 = (i*n+j)*8
	leaq    (%r14, %r8), %r8    # r8 = &A[i*n+j]

	movlpd  (%r8), %xmm1

	# Load tmp[i]
	# tmp is at rbp, element i is at rbp + i*8
	movq    %rcx, %r8
	shlq    $3, %r8
	leaq    (%rbp, %r8), %r8    # r8 = &tmp[i]
	movlpd  (%r8), %xmm2

	# Multiply and add
	mulpd   %xmm2, %xmm1
	addpd   %xmm1, %xmm0

	incl    %rcx
	jmp     L_col_inner

L_col_inner_done:
	# Horizontal add
	movapd  %xmm0, %xmm1
	shufpd  $0x1, %xmm1, %xmm1
	addpd   %xmm1, %xmm0

	# Store y[j]
	# y is at rbx, element j is at rbx + j*8
	# j = rax
	movq    %rax, %rcx
	shlq    $3, %rcx
	leaq    (%rbx, %rcx), %rcx
	movlpd  %xmm0, (%rcx)

	incl    %rax
	jmp     L_col_start

L_step2_done:
	# Epilogue
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
