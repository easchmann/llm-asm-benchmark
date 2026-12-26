	.globl cg
	.text
	.p2align 4

cg:
	# System V calling convention:
	# rdi = nx, rsi = ny, rdx = nz, rcx = iters
	# r8 = b, r9 = x, r10 = work

	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	subq    $200, %rsp

	# Stack frame layout (offsets from rsp):
	#  0(%rsp)   = nx
	#  8(%rsp)   = ny
	# 16(%rsp)   = nz
	# 24(%rsp)   = iters
	# 32(%rsp)   = b
	# 40(%rsp)   = x
	# 48(%rsp)   = work
	# 56(%rsp)   = n
	# 64(%rsp)   = ny_nz
	# 72(%rsp)   = r
	# 80(%rsp)   = p
	# 88(%rsp)   = q
	# 96(%rsp)   = rr (double)
	# 104(%rsp)  = rr_new (double)
	# 112(%rsp)  = alpha (double)
	# 120(%rsp)  = beta (double)

	movq    %rdi,  0(%rsp)
	movq    %rsi,  8(%rsp)
	movq    %rdx, 16(%rsp)
	movq    %rcx, 24(%rsp)
	movq    %r8,  32(%rsp)
	movq    %r9,  40(%rsp)
	movq    %r10, 48(%rsp)

	# n = nx * ny * nz
	movq    0(%rsp), %rax
	imulq   8(%rsp), %rax
	imulq   16(%rsp), %rax
	movq    %rax, 56(%rsp)

	# ny_nz = ny * nz
	movq    8(%rsp), %rax
	imulq   16(%rsp), %rax
	movq    %rax, 64(%rsp)

	# r = work
	movq    48(%rsp), %rax
	movq    %rax, 72(%rsp)

	# p = work + n*8
	movq    56(%rsp), %rcx
	shlq    $3, %rcx
	leaq    (48(%rsp), %rcx), %rax
	movq    %rax, 80(%rsp)

	# q = work + 2*n*8
	movq    56(%rsp), %rcx
	shlq    $4, %rcx
	leaq    (48(%rsp), %rcx), %rax
	movq    %rax, 88(%rsp)

	# ========== apply(x, q) ==========
	# u = x (40(%rsp)), v = q (88(%rsp))
	movq    40(%rsp), %rsi     # u
	movq    88(%rsp), %rdi     # v
	xorl    %eax, %eax
.Lapply1_i:
	cmpq    0(%rsp), %rax
	jge     .Lapply1_done
	movq    8(%rsp), %rbx
	movq    %rax, %r12
	imulq   8(%rsp), %r12      # i*ny
	xorl    %ebx, %ebx
.Lapply1_j:
	cmpq    8(%rsp), %rbx
	jge     .Lapply1_next_i
	movq    8(%rsp), %r13
	addq    %rbx, %r13         # i*ny + j
	imulq   16(%rsp), %r13     # (i*ny+j)*nz
	xorl    %ecx, %ecx
.Lapply1_k:
	cmpq    16(%rsp), %rcx
	jge     .Lapply1_next_j
	addq    %rcx, %r13         # c = (i*ny+j)*nz + k
	# s = 6.0 * u[c]
	movsd   (%rsi, %r13, 8), %xmm0
	movsd   .Lconst_6(%rip), %xmm1
	mulsd   %xmm1, %xmm0
	# if (i > 0) s -= u[c - ny_nz]
	testq   %rax, %rax
	jle     .Lapply1_no_im1
	movq    %r13, %r14
	subq    64(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply1_no_im1:
	# if (i < nx - 1) s -= u[c + ny_nz]
	movq    %rax, %r14
	decq    %r14
	cmpq    0(%rsp), %r14
	jge     .Lapply1_no_ip1
	movq    %r13, %r14
	addq    64(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply1_no_ip1:
	# if (j > 0) s -= u[c - nz]
	testq   %rbx, %rbx
	jle     .Lapply1_no_jm1
	movq    %r13, %r14
	subq    16(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply1_no_jm1:
	# if (j < ny - 1) s -= u[c + nz]
	movq    %rbx, %r14
	decq    %r14
	cmpq    8(%rsp), %r14
	jge     .Lapply1_no_jp1
	movq    %r13, %r14
	addq    16(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply1_no_jp1:
	# if (k > 0) s -= u[c - 1]
	testq   %rcx, %rcx
	jle     .Lapply1_no_km1
	movq    %r13, %r14
	decq    %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply1_no_km1:
	# if (k < nz - 1) s -= u[c + 1]
	movq    %rcx, %r14
	decq    %r14
	cmpq    16(%rsp), %r14
	jge     .Lapply1_no_kp1
	movq    %r13, %r14
	incq    %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply1_no_kp1:
	movsd   %xmm0, (%rdi, %r13, 8)
	incq    %rcx
	jmp     .Lapply1_k
.Lapply1_next_j:
	incq    %rbx
	jmp     .Lapply1_j
.Lapply1_next_i:
	incq    %rax
	jmp     .Lapply1_i
.Lapply1_done:

	# ========== r[i] = b[i] - q[i]; p[i] = r[i] ==========
	movq    32(%rsp), %rsi     # b
	movq    88(%rsp), %rdi     # q
	movq    72(%rsp), %rbx     # r
	movq    80(%rsp), %r11     # p
	xorl    %eax, %eax
.Linit_loop:
	cmpq    56(%rsp), %rax
	jge     .Linit_done
	movsd   (%rsi, %rax, 8), %xmm0
	movsd   (%rdi, %rax, 8), %xmm1
	subsd   %xmm1, %xmm0
	movsd   %xmm0, (%rbx, %rax, 8)
	movsd   %xmm0, (%r11, %rax, 8)
	incq    %rax
	jmp     .Linit_loop
.Linit_done:

	# ========== rr = dot(n, r, r) ==========
	movq    72(%rsp), %rsi     # r
	xorps   %xmm0, %xmm0
	xorl    %eax, %eax
.Ldot_rr:
	cmpq    56(%rsp), %rax
	jge     .Ldot_rr_done
	movsd   (%rsi, %rax, 8), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	incq    %rax
	jmp     .Ldot_rr
.Ldot_rr_done:
	movsd   %xmm0, 96(%rsp)

	# ========== Main loop ==========
	movq    24(%rsp), %rax
	testq   %rax, %rax
	jle     .Lcg_return

.Lmain_loop:
	# ========== apply(p, q) ==========
	movq    80(%rsp), %rsi     # u = p
	movq    88(%rsp), %rdi     # v = q
	xorl    %eax, %eax
.Lapply2_i:
	cmpq    0(%rsp), %rax
	jge     .Lapply2_done
	movq    8(%rsp), %rbx
	movq    %rax, %r12
	imulq   8(%rsp), %r12
	xorl    %ebx, %ebx
.Lapply2_j:
	cmpq    8(%rsp), %rbx
	jge     .Lapply2_next_i
	movq    8(%rsp), %r13
	addq    %rbx, %r13
	imulq   16(%rsp), %r13
	xorl    %ecx, %ecx
.Lapply2_k:
	cmpq    16(%rsp), %rcx
	jge     .Lapply2_next_j
	addq    %rcx, %r13
	movsd   (%rsi, %r13, 8), %xmm0
	movsd   .Lconst_6(%rip), %xmm1
	mulsd   %xmm1, %xmm0
	testq   %rax, %rax
	jle     .Lapply2_no_im1
	movq    %r13, %r14
	subq    64(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply2_no_im1:
	movq    %rax, %r14
	decq    %r14
	cmpq    0(%rsp), %r14
	jge     .Lapply2_no_ip1
	movq    %r13, %r14
	addq    64(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply2_no_ip1:
	testq   %rbx, %rbx
	jle     .Lapply2_no_jm1
	movq    %r13, %r14
	subq    16(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply2_no_jm1:
	movq    %rbx, %r14
	decq    %r14
	cmpq    8(%rsp), %r14
	jge     .Lapply2_no_jp1
	movq    %r13, %r14
	addq    16(%rsp), %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply2_no_jp1:
	testq   %rcx, %rcx
	jle     .Lapply2_no_km1
	movq    %r13, %r14
	decq    %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply2_no_km1:
	movq    %rcx, %r14
	decq    %r14
	cmpq    16(%rsp), %r14
	jge     .Lapply2_no_kp1
	movq    %r13, %r14
	incq    %r14
	movsd   (%rsi, %r14, 8), %xmm2
	subsd   %xmm2, %xmm0
.Lapply2_no_kp1:
	movsd   %xmm0, (%rdi, %r13, 8)
	incq    %rcx
	jmp     .Lapply2_k
.Lapply2_next_j:
	incq    %rbx
	jmp     .Lapply2_j
.Lapply2_next_i:
	incq    %rax
	jmp     .Lapply2_i
.Lapply2_done:

	# ========== alpha = rr / dot(n, p, q) ==========
	movq    80(%rsp), %rsi     # p
	movq    88(%rsp), %rdi     # q
	xorps   %xmm0, %xmm0
	xorl    %eax, %eax
.Ldot_pq:
	cmpq    56(%rsp), %rax
	jge     .Ldot_pq_done
	movsd   (%rsi, %rax, 8), %xmm1
	movsd   (%rdi, %rax, 8), %xmm2
	mulsd   %xmm2, %xmm1
	addsd   %xmm1, %xmm0
	incq    %rax
	jmp     .Ldot_pq
.Ldot_pq_done:
	movsd   96(%rsp), %xmm1
	divsd   %xmm0, %xmm1
	movsd   %xmm1, 112(%rsp)   # alpha

	# ========== x[i] += alpha*p[i]; r[i] -= alpha*q[i] ==========
	movq    40(%rsp), %rsi     # x
	movq    80(%rsp), %rdi     # p
	movq    72(%rsp), %rbx     # r
	movq    88(%rsp), %r11     # q
	xorl    %eax, %eax
.Lupd_loop:
	cmpq    56(%rsp), %rax
	jge     .Lupd_done
	movsd   112(%rsp), %xmm1   # alpha
	movsd   (%rdi, %rax, 8), %xmm2   # p[i]
	mulsd   %xmm1, %xmm2                  # alpha * p[i]
	movsd   (%rsi, %rax, 8), %xmm3       # x[i]
	addsd   %xmm2, %xmm3
	movsd   %xmm3, (%rsi, %rax, 8)       # x[i] = x[i] + alpha*p[i]

	movsd   112(%rsp), %xmm1   # alpha
	movsd   (%r11, %rax, 8), %xmm2   # q[i]
	mulsd   %xmm1, %xmm2                  # alpha * q[i]
	movsd   (%rbx, %rax, 8), %xmm3       # r[i]
	subsd   %xmm2, %xmm3
	movsd   %xmm3, (%rbx, %rax, 8)       # r[i] = r[i] - alpha*q[i]

	incq    %rax
	jmp     .Lupd_loop
.Lupd_done:

	# ========== rr_new = dot(n, r, r) ==========
	movq    72(%rsp), %rsi
	xorps   %xmm0, %xmm0
	xorl    %eax, %eax
.Ldot_rrnew:
	cmpq    56(%rsp), %rax
	jge     .Ldot_rrnew_done
	movsd   (%rsi, %rax, 8), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	incq    %rax
	jmp     .Ldot_rrnew
.Ldot_rrnew_done:
	movsd   %xmm0, 104(%rsp)   # rr_new

	# ========== beta = rr_new / rr ==========
	movsd   96(%rsp), %xmm1     # rr
	movsd   104(%rsp), %xmm0    # rr_new
	divsd   %xmm1, %xmm0        # beta = rr_new / rr
	movsd   %xmm0, 120(%rsp)    # beta
	movsd   104(%rsp), 96(%rsp) # rr = rr_new

	# ========== p[i] = r[i] + beta * p[i] ==========
	movq    72(%rsp), %rsi     # r
	movq    80(%rsp), %rdi     # p
	xorl    %eax, %eax
.Lupd_p:
	cmpq    56(%rsp), %rax
	jge     .Lupd_p_done
	movsd   120(%rsp), %xmm1   # beta
	movsd   (%rdi, %rax, 8), %xmm2   # p[i]
	mulsd   %xmm1, %xmm2                  # beta * p[i]
	movsd   (%rsi, %rax, 8), %xmm3       # r[i]
	addsd   %xmm2, %xmm3
	movsd   %xmm3, (%rdi, %rax, 8)       # p[i] = r[i] + beta*p[i]
	incq    %rax
	jmp     .Lupd_p
.Lupd_p_done:

	# Next iteration
	movq    24(%rsp), %rax
	decq    %rax
	testq   %rax, %rax
	jg      .Lmain_loop

.Lcg_return:
	# Return rr (last value) in xmm0
	movsd   96(%rsp), %xmm0

	addq    $200, %rsp
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.section .rodata
	.align 8
.Lconst_6:
	.double 6.0
	.previous
