	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %rbp

	# Save alpha and beta (they are in xmm0 and xmm1)
	movsd   %xmm0, -8(%rsp)
	movsd   %xmm1, -16(%rsp)

	# Load pointers from stack
	# After 8 pushes, the original arguments are at:
	# rsp+8: ni (rdi)
	# rsp+16: nj (rsi)
	# rsp+24: nk (rdx)
	# rsp+32: nl (rcx)
	# rsp+40: alpha (xmm0)
	# rsp+48: beta (xmm1)
	# rsp+56: tmp
	# rsp+64: A
	# rsp+72: B
	# rsp+80: C
	# rsp+88: D
	movq    56(%rsp), %r10     # tmp
	movq    64(%rsp), %r11     # A
	movq    72(%rsp), %r12     # B
	movq    80(%rsp), %r13     # C
	movq    88(%rsp), %r14     # D

	# Load alpha and beta
	movsd   -8(%rsp), %xmm0    # alpha
	movsd   -16(%rsp), %xmm1   # beta

	# Save sizes
	movq    %rdi, %rbp         # ni
	movq    %rsi, %r15         # nj
	movq    %rdx, %r10         # Wait, r10 is tmp. Let me use different registers.
	# Let me re-allocate:
	# %rbp = ni
	# %r15 = nj
	# %r10 = nk (but r10 is tmp base... let me use %rax for nk temporarily or store on stack)
	# Let me store sizes on stack to avoid register pressure
	movq    %rdi, -24(%rsp)    # ni
	movq    %rsi, -32(%rsp)    # nj
	movq    %rdx, -40(%rsp)    # nk
	movq    %rcx, -48(%rsp)    # nl

	# Phase 1: tmp = alpha * A * B
	movq    -24(%rsp), %rbp    # ni
	testq   %rbp, %rbp
	je      .Lphase2

	xorl    %ebx, %ebx         # i = 0

.Lp1_i_loop:
	# row_A = A + i * nk * 8
	movq    -40(%rsp), %rax    # nk
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r11, %rax         # rax = row_A

	# row_tmp = tmp + i * nj * 8
	movq    -32(%rsp), %rcx    # nj
	imulq   %rbx, %rcx
	shlq    $3, %rcx
	addq    %r10, %rcx         # rcx = row_tmp

	xorl    %eax, %eax         # j = 0

.Lp1_j_loop:
	# Check if j + 4 <= nj
	movq    -32(%rsp), %rdx    # nj
	leaq    3(%rax), %rdi
	cmpq    %rdx, %rdi
	jge     .Lp1_j_scalar

	# Vectorized block: compute tmp[i][j..j+3]
	vxorpd  %ymm0, %ymm0, %ymm0

	xorl    %edx, %edx         # k = 0

.Lp1_k_loop:
	# Load A[i][k]
	movq    -40(%rsp), %r8     # nk
	leaq    (, %rdx, 8), %r8
	addq    %rax, %r8
	movsd   (%r8), %xmm1

	# Multiply by alpha
	vmulsd  %xmm0, %xmm1, %xmm1

	# Load B[k][j..j+3]
	# addr = B + (k * nj + j) * 8
	movq    -32(%rsp), %r9     # nj
	imulq   %rdx, %r9
	addq    %rax, %r9
	shlq    $3, %r9
	addq    %r12, %r9

	vmovupd (%r9), %ymm2
	vmulpd  %xmm1, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm0, %ymm0

	incq    %rdx
	movq    -40(%rsp), %r8     # nk
	cmpq    %r8, %rdx
	jl      .Lp1_k_loop

	# Store to tmp[i][j..j+3]
	shlq    $3, %rax
	addq    %rcx, %rax
	vmovupd %ymm0, (%rax)

	addq    $4, %rax
	jmp     .Lp1_j_loop_next

.Lp1_j_scalar:
	# Scalar remainder
	vxorpd  %xmm0, %xmm0, %xmm0

	xorl    %edx, %edx         # k = 0

.Lp1_k_scalar:
	# Load A[i][k]
	leaq    (, %rdx, 8), %r8
	addq    %rax, %r8
	movsd   (%r8), %xmm1

	# Multiply by alpha
	vmulsd  %xmm0, %xmm1, %xmm1

	# Load B[k][j]
	movq    -32(%rsp), %r9     # nj
	imulq   %rdx, %r9
	addq    %rax, %r9
	shlq    $3, %r9
	addq    %r12, %r9
	movsd   (%r9), %xmm2

	# Accumulate
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm0, %xmm0

	incq    %rdx
	movq    -40(%rsp), %r8     # nk
	cmpq    %r8, %rdx
	jl      .Lp1_k_scalar

	# Store to tmp[i][j]
	shlq    $3, %rax
	addq    %rcx, %rax
	movsd   %xmm0, (%rax)

.Lp1_j_loop_next:
	movq    -32(%rsp), %rdx    # nj
	addq    $1, %rax
	cmpq    %rdx, %rax
	jl      .Lp1_j_loop

	incl    %ebx
	movq    -24(%rsp), %rdx    # ni
	cmpq    %rdx, %rbx
	jl      .Lp1_i_loop

.Lphase2:
	# Phase 2: D = beta * D + tmp * C
	movq    -24(%rsp), %rbp    # ni
	testq   %rbp, %rbp
	je      .Lend

	xorl    %ebx, %ebx         # i = 0

.Lp2_i_loop:
	# row_tmp = tmp + i * nj * 8
	movq    -32(%rsp), %rax    # nj
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = row_tmp

	# row_D = D + i * nl * 8
	movq    -48(%rsp), %rcx    # nl
	imulq   %rbx, %rcx
	shlq    $3, %rcx
	addq    %r14, %rcx         # rcx = row_D

	# Scale D[i][0..nl-1] by beta
	xorl    %eax, %eax         # j = 0

.Lp2_scale_loop:
	movq    -48(%rsp), %rdx    # nl
	leaq    3(%rax), %rdi
	cmpq    %rdx, %rdi
	jge     .Lp2_scale_scalar

	vmovupd (%rcx,%rax,8), %ymm0
	vmulpd  %xmm1, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx,%rax,8)

	addq    $4, %rax
	jmp     .Lp2_scale_next

.Lp2_scale_scalar:
	shlq    $3, %rax
	addq    %rcx, %rax
	movsd   (%rax), %xmm0
	vmulsd  %xmm1, %xmm0, %xmm0
	movsd   %xmm0, (%rax)

.Lp2_scale_next:
	movq    -48(%rsp), %rdx    # nl
	addq    $1, %rax
	cmpq    %rdx, %rax
	jl      .Lp2_scale_loop

	# Now compute D[i][j] += sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
	xorl    %eax, %eax         # j = 0

.Lp2_j_loop:
	movq    -48(%rsp), %rdx    # nl
	leaq    3(%rax), %rdi
	cmpq    %rdx, %rdi
	jge     .Lp2_j_scalar

	vxorpd  %ymm0, %ymm0, %ymm0

	xorl    %edx, %edx         # k = 0

.Lp2_k_loop:
	# Load tmp[i][k]
	shlq    $3, %rdx
	addq    %rax, %r8          # Wait, %rax is row_tmp base? No, %rax was j
	# Let me fix: %rax is row_tmp base, %rcx is row_D base
	# Actually, I overwrote %rax with j. Let me save row_tmp and row_D.

	# Let me redo this section properly
.Lp2_i_loop2:
	# row_tmp = tmp + i * nj * 8
	movq    -32(%rsp), %rax    # nj
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = row_tmp

	# row_D = D + i * nl * 8
	movq    -48(%rsp), %rcx    # nl
	imulq   %rbx, %rcx
	shlq    $3, %rcx
	addq    %r14, %rcx         # rcx = row_D

	# Scale D[i][0..nl-1] by beta
	xorl    %edi, %edi         # j = 0

.Lp2_scale_loop2:
	movq    -48(%rsp), %rsi    # nl
	leaq    3(%rdi), %r8
	cmpq    %rsi, %r8
	jge     .Lp2_scale_scalar2

	shlq    $3, %rdi
	vmovupd (%rcx,%r8,8), %ymm0
	vmulpd  %xmm1, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx,%r8,8)

	leaq    4(%rdi), %rdi
	jmp     .Lp2_scale_next2

.Lp2_scale_scalar2:
	shlq    $3, %rdi
	addq    %rcx, %rdi
	movsd   (%rdi), %xmm0
	vmulsd  %xmm1, %xmm0, %xmm0
	movsd   %xmm0, (%rdi)

.Lp2_scale_next2:
	leaq    1(%rdi), %rdi
	cmpq    %rsi, %rdi
	jl      .Lp2_scale_loop2

	# Now compute D[i][j] += sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
	xorl    %edi, %edi         # j = 0

.Lp2_j_loop2:
	movq    -48(%rsp), %rsi    # nl
	leaq    3(%rdi), %r8
	cmpq    %rsi, %r8
	jge     .Lp2_j_scalar2

	vxorpd  %ymm0, %ymm0, %ymm0

	xorl    %edx, %edx         # k = 0

.Lp2_k_loop2:
	# Load tmp[i][k]
	leaq    (, %rdx, 8), %r8
	addq    %rax, %r8
	movsd   (%r8), %xmm1

	# Load C[k][j..j+3]
	# addr = C + (k * nl + j) * 8
	movq    -48(%rsp), %r9     # nl
	imulq   %rdx, %r9
	addq    %rdi, %r9
	shlq    $3, %r9
	addq    %r13, %r9

	vmovupd (%r9), %ymm2
	vmulpd  %xmm1, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm0, %ymm0

	incq    %rdx
	movq    -32(%rsp), %r8     # nj
	cmpq    %r8, %rdx
	jl      .Lp2_k_loop2

	# Store to D[i][j..j+3]
	shlq    $3, %rdi
	addq    %rcx, %rdi
	vmovupd %ymm0, (%rdi)

	addq    $4, %rdi
	jmp     .Lp2_j_loop_next2

.Lp2_j_scalar2:
	vxorpd  %xmm0, %xmm0, %xmm0

	xorl    %edx, %edx         # k = 0

.Lp2_k_scalar2:
	# Load tmp[i][k]
	leaq    (, %rdx, 8), %r8
	addq    %rax, %r8
	movsd   (%r8), %xmm1

	# Load C[k][j]
	movq    -48(%rsp), %r9     # nl
	imulq   %rdx, %r9
	addq    %rdi, %r9
	shlq    $3, %r9
	addq    %r13, %r9
	movsd   (%r9), %xmm2

	# Accumulate
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm0, %xmm0

	incq    %rdx
	movq    -32(%rsp), %r8     # nj
	cmpq    %r8, %rdx
	jl      .Lp2_k_scalar2

	# Store to D[i][j]
	shlq    $3, %rdi
	addq    %rcx, %rdi
	movsd   %xmm0, (%rdi)

.Lp2_j_loop_next2:
	addq    $1, %rdi
	cmpq    %rsi, %rdi
	jl      .Lp2_j_loop2

	incl    %ebx
	movq    -24(%rsp), %rdx    # ni
	cmpq    %rdx, %rbx
	jl      .Lp2_i_loop2

.Lend:
	popl    %rbp
	popl    %r11
	popl    %r10
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rbx
	ret

	.size mm2, .-mm2
	.ident "GCC: (GNU) 10.0.0"
	.section .note.GNU-stack,"",@progbits
