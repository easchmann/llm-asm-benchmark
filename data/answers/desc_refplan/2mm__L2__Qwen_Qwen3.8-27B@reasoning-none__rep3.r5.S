	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C,
#          double *D)
#
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B (rsp), C (rsp+8), D (rsp+16)

mm2:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %r8
	pushq   %r9
	pushq   %rax
	pushq   %rcx
	pushq   %rdx
	pushq   %rsi
	pushq   %rdi
	# 15 pushes, 120 bytes

	# Load stack arguments (B, C, D)
	movq    120(%rsp), %r10    # B
	movq    128(%rsp), %r11    # C
	movq    136(%rsp), %r12    # D

	# Save sizes in callee-saved registers
	movq    %rdi, %r13         # ni
	movq    %rsi, %r14         # nj
	movq    %rdx, %r15         # nk
	movq    %rcx, %rbp         # nl

	# r8 = tmp base, r9 = A base, r10 = B base, r11 = C base, r12 = D base
	# xmm0 = alpha, xmm1 = beta

	# ============================================================
	# Phase 1: tmp = alpha * A * B
	# ============================================================

	movq    $0, %rbx           # i = 0
.Lp1_i_loop:
	cmpq    %r13, %rbx
	je      .Lp1_i_done

	# &tmp[i][0] = tmp + i * nj * 8
	movq    %rbx, %rax
	imulq   %r14, %rax
	shlq    $3, %rax
	leaq    (%r8,%rax), %rax   # rax = &tmp[i][0]

	# &A[i][0] = A + i * nk * 8
	movq    %rbx, %rcx
	imulq   %r15, %rcx
	shlq    $3, %rcx
	leaq    (%r9,%rcx), %rcx   # rcx = &A[i][0]

	# Zero tmp[i][0..nj-1]
	# Vector part: (nj/4) groups of 4 doubles
	movq    %r14, %rax
	shrq    $2, %rax           # rax = nj / 4
	vxorps  %ymm3, %ymm3       # zero ymm3
	movq    $0, %r10           # r10 = vector counter
.Lp1_zero_v:
	cmpq    %rax, %r10
	je      .Lp1_zero_s
	vmovupd %ymm3, 0(%rcx,%r10,32)  # tmp[i][j4*4 .. j4*4+3] = 0
	addq    $1, %r10
	jmp     .Lp1_zero_v
.Lp1_zero_s:
	# Scalar part: nj % 4 elements
	movq    %r14, %rax
	andq    $3, %rax           # rax = nj % 4
	movq    %r14, %rcx
	shrq    $2, %rcx
	imulq   $32, %rcx          # rcx = (nj/4) * 32 bytes offset to scalar start
	# rcx already holds &A[i][0] offset... wait, no.
	# Actually rcx = &A[i][0]. We need to work with tmp row.
	# Let me recompute tmp scalar start
	movq    %r14, %rax
	shrq    $2, %rax
	imulq   $32, %rax          # rax = (nj/4) * 32
	# &tmp[i][nj/4*4] = tmp[i][0] + rax
	leaq    (%r8), %rcx        # temp, will add i*nj*8
	movq    %rbx, %r10
	imulq   %r14, %r10
	shlq    $3, %r10
	leaq    (%r8,%r10), %rcx
	leaq    (%rcx,%rax), %rcx  # rcx = &tmp[i][nj/4*4]
	movq    %r14, %rax
	andq    $3, %rax           # rax = nj % 4
.Lp1_zero_s2:
	testq   %rax, %rax
	je      .Lp1_k_start
	movsd   $0.0, 0(%rcx)
	addq    $8, %rcx
	subq    $1, %rax
	jmp     .Lp1_zero_s2
.Lp1_k_start:
	# k loop: for k = 0 to nk-1
	movq    $0, %r10           # k = 0
.Lp1_k_loop:
	cmpq    %r15, %r10
	je      .Lp1_k_done

	# s = alpha * A[i][k]
	# &A[i][k] = &A[i][0] + k * 8
	movq    %rbx, %rax
	imulq   %r15, %rax
	shlq    $3, %rax
	leaq    (%r9,%rax), %rax   # rax = &A[i][0]
	leaq    (,%r10,8), %rcx
	leaq    (%rax,%rcx), %rax  # rax = &A[i][k]

	movsd   0(%rax), %xmm2
	vmulsd  %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2  # ymm2 = s broadcast

	# &B[k][0] = B + k * nj * 8
	movq    %r10, %rax
	imulq   %r14, %rax
	shlq    $3, %rax
	leaq    (%r10,%rax), %rax  # Wait, r10 is k, not B base
	leaq    (%r10,%rax), %rax
	# r10 = B base! I overwrote it. Let me reload B.
	movq    120(%rsp), %r11    # r11 = B (temporarily)
	movq    %r10, %rax         # rax = k
	imulq   %r14, %rax
	shlq    $3, %rax
	leaq    (%r11,%rax), %rax  # rax = &B[k][0]

	# &tmp[i][0]
	movq    %rbx, %rcx
	imulq   %r14, %rcx
	shlq    $3, %rcx
	leaq    (%r8,%rcx), %rcx   # rcx = &tmp[i][0]

	# j vector loop: (nj/4) groups
	movq    %r14, %rax
	shrq    $2, %rax           # rax = nj/4
	testq   %rax, %rax
	je      .Lp1_js
	movq    $0, %r11           # r11 = j4 counter
.Lp1_jv:
	cmpq    %rax, %r11
	je      .Lp1_js
	vmovupd 0(%rax,%r11,32), %ymm3
	vmulpd  %ymm2, %ymm3, %ymm3
	vaddpd  %ymm3, 0(%rcx,%r11,32), %ymm3
	vmovupd %ymm3, 0(%rcx,%r11,32)
	addq    $1, %r11
	jmp     .Lp1_jv
.Lp1_js:
	# Scalar part
	movq    %r14, %rax
	andq    $3, %rax           # rax = nj % 4
	testq   %rax, %rax
	je      .Lp1_k_done
	# Offset to scalar part
	movq    %r14, %rcx
	shrq    $2, %rcx
	imulq   $32, %rcx          # rcx = (nj/4) * 32
	# &tmp[i][nj/4*4]
	leaq    (%r8), %r10
	movq    %rbx, %r11
	imulq   %r14, %r11
	shlq    $3, %r11
	leaq    (%r8,%r11), %r10
	leaq    (%r10,%rcx), %r10  # r10 = &tmp[i][nj/4*4]
	# &B[k][nj/4*4]
	leaq    (%rax,%rcx), %rax  # rax = &B[k][nj/4*4]
.Lp1_js2:
	testq   %rax, %rax
	je      .Lp1_k_done
	movsd   0(%r10), %xmm3
	vmulsd  %xmm2, %xmm3, %xmm3
	addsd   %xmm3, 0(%r10), %xmm3
	movsd   %xmm3, 0(%r10)
	addq    $8, %r10
	addq    $8, %rax
	subq    $1, %rax
	jmp     .Lp1_js2
.Lp1_k_done:

	addq    $1, %rbx           # i++
	jmp     .Lp1_i_loop
.Lp1_i_done:

	# ============================================================
	# Phase 2: D = beta * D + tmp * C
	# ============================================================

	vbroadcastsd %xmm1, %ymm1  # ymm1 = beta broadcast

	movq    $0, %rbx           # i = 0
.Lp2_i_loop:
	cmpq    %r13, %rbx
	je      .Lp2_i_done

	# &tmp[i][0] = tmp + i*nj*8
	movq    %rbx, %rax
	imulq   %r14, %rax
	shlq    $3, %rax
	leaq    (%r8,%rax), %rax   # rax = &tmp[i][0]

	# &D[i][0] = D + i*nl*8
	movq    %rbx, %rcx
	imulq   %rbp, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %rcx  # rcx = &D[i][0]

	# Scale D row by beta
	# Vector part
	movq    %rbp, %rax
	shrq    $2, %rax           # rax = nl/4
	movq    $0, %r10
.Lp2_scale_v:
	cmpq    %rax, %r10
	je      .Lp2_scale_s
	vmovupd 0(%rcx,%r10,32), %ymm2
	vmulpd  %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, 0(%rcx,%r10,32)
	addq    $1, %r10
	jmp     .Lp2_scale_v
.Lp2_scale_s:
	# Scalar part
	movq    %rbp, %rax
	andq    $3, %rax           # rax = nl % 4
	testq   %rax, %rax
	je      .Lp2_j_start
	movq    %rbp, %rcx
	shrq    $2, %rcx
	imulq   $32, %rcx          # rcx = (nl/4) * 32
	# &D[i][nl/4*4]
	leaq    (%r12), %r10
	movq    %rbx, %r11
	imulq   %rbp, %r11
	shlq    $3, %r11
	leaq    (%r12,%r11), %r10
	leaq    (%r10,%rcx), %r10  # r10 = &D[i][nl/4*4]
.Lp2_scale_s2:
	testq   %rax, %rax
	je      .Lp2_j_start
	vmulsd  %xmm1, 0(%r10), %xmm2
	vmovupd %xmm2, 0(%r10)
	addq    $8, %r10
	subq    $1, %rax
	jmp     .Lp2_scale_s2
.Lp2_j_start:

	# j loop: for j = 0 to nj-1
	movq    $0, %r10           # j = 0
.Lp2_j_loop:
	cmpq    %r14, %r10
	je      .Lp2_j_done

	# s = tmp[i][j]
	leaq    (,%r10,8), %rax
	vmovupd 0(%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# &C[j][0] = C + j*nl*8
	movq    %r10, %rax
	imulq   %rbp, %rax
	shlq    $3, %rax
	leaq    (%r11,%rax), %rax  # rax = &C[j][0]

	# &D[i][0]
	movq    %rbx, %rcx
	imulq   %rbp, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %rcx  # rcx = &D[i][0]

	# l vector loop: (nl/4) groups
	movq    %rbp, %rax
	shrq    $2, %rax           # rax = nl/4
	testq   %rax, %rax
	je      .Lp2_ls
	movq    $0, %r11           # r11 = l4 counter
.Lp2_lv:
	cmpq    %rax, %r11
	je      .Lp2_ls
	vmovupd 0(%rax,%r11,32), %ymm3
	vmulpd  %ymm2, %ymm3, %ymm3
	vaddpd  %ymm3, 0(%rcx,%r11,32), %ymm3
	vmovupd %ymm3, 0(%rcx,%r11,32)
	addq    $1, %r11
	jmp     .Lp2_lv
.Lp2_ls:
	# Scalar part
	movq    %rbp, %rax
	andq    $3, %rax           # rax = nl % 4
	testq   %rax, %rax
	je      .Lp2_j_done
	movq    %rbp, %rcx
	shrq    $2, %rcx
	imulq   $32, %rcx          # rcx = (nl/4) * 32
	# &C[j][nl/4*4]
	leaq    (%r11), %r10
	movq    %r10, %r11
	imulq   %rbp, %r11
	shlq    $3, %r11
	leaq    (%r11,%rcx), %r11  # r11 = &C[j][nl/4*4]
	# &D[i][nl/4*4]
	leaq    (%r12), %r10
	movq    %rbx, %rax
	imulq   %rbp, %rax
	shlq    $3, %rax
	leaq    (%r12,%rax), %r10
	leaq    (%r10,%rcx), %r10  # r10 = &D[i][nl/4*4]
.Lp2_ls2:
	testq   %rax, %rax
	je      .Lp2_j_done
	movsd   0(%r11), %xmm3
	vmulsd  %xmm2, %xmm3, %xmm3
	addsd   %xmm3, 0(%r10), %xmm3
	movsd   %xmm3, 0(%r10)
	addq    $8, %r11
	addq    $8, %r10
	subq    $1, %rax
	jmp     .Lp2_ls2
.Lp2_j_done:

	addq    $1, %rbx           # i++
	jmp     .Lp2_i_loop
.Lp2_i_done:

	vzeroupper
	addq    $120, %rsp
	popq    %rdi
	popq    %rsi
	popq    %rdx
	popq    %rcx
	popq    %rax
	popq    %r9
	popq    %r8
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
	.size mm2, .-mm2
