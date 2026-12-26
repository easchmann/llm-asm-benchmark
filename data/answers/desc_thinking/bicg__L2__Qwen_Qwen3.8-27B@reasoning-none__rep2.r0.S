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
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	# Align stack to 16 bytes for SSE/AVX
	# After 7 pushes, we have 7*8=56 bytes plus return address.
	# Let's just use proper alignment.
	
	# Set up registers
	movq    %rdi, %r12      # m
	movq    %rsi, %r13      # n
	movq    %rdx, %r14      # A
	movq    %rcx, %r15      # s
	movq    %r8,  %rbx      # q
	movq    %r9,  %r10      # p
	movq    8(%rsp), %r11   # r

	# Zero initialize s and q
	# s has m elements, q has n elements
	# We'll use the loops to compute them, but let's first zero them out.
	
	# Compute s = A^T r
	# s[j] = sum_i A[i*m + j] * r[i]
	# For j from 0 to m-1:
	#   s[j] = 0
	#   for i from 0 to n-1:
	#     s[j] += A[i*m + j] * r[i]
	
	# Initialize s to zero
	movq    %r12, %rcx      # rcx = m (count of elements in s)
	jmp     .Lzero_s_done
.Lzero_s_loop:
	addsd   $0.0, %xmm0     # ensure zero
	# Actually, let's just use xorpd
	xorpd   %xmm0, %xmm0
	movsd   %xmm0, 0(%r15,%rcx,8)
	subq    $1, %rcx
	jnz     .Lzero_s_loop
.Lzero_s_done:
	
	# Now compute s[j] = sum over i of A[i*m+j] * r[i]
	# Outer loop over j (0 to m-1)
	movq    $0, %rcx        # j
.Ls_outer:
	cmpq    %r12, %rcx
	jge     .Ls_outer_done
	
	# Inner loop over i (0 to n-1)
	movq    $0, %rdi        # i
	movsd   $0.0, %xmm0     # s[j] accumulator (start at 0)
.Ls_inner:
	cmpq    %r13, %rdi
	jge     .Ls_inner_done
	
	# A[i*m + j] = A + (i*m + j) * 8
	# r[i] = r + i*8
	# Load A[i*m+j]
	movq    %r13, %rax
	mulq    %r12, %rax      # rax = i * m  -- wait, %r13 is n, %r12 is m
	# Actually: offset = i * m + j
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
	#   q[i] = 0
	#   for j from 0 to m-1:
	#     q[i] += A[i*m + j] * p[j]
	
	# Initialize q to zero
	movq    %r13, %rcx      # rcx = n
.Lzero_q_loop:
	xorpd   %xmm0, %xmm0
	movsd   %xmm0, 0(%rbx,%rcx,8)
	subq    $1, %rcx
	jnz     .Lzero_q_loop
	
	# Compute q[i]
	movq    $0, %rcx        # i
.Lq_outer:
	cmpq    %r13, %rcx
	jge     .Lq_outer_done
	
	movq    $0, %rdi        # j
	movsd   $0.0, %xmm0     # q[i] accumulator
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
	
	# Epilogue
	leave
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
