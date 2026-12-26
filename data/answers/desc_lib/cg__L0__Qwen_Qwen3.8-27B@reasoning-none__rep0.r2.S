	.text
	.globl cg
	.type cg, @function

	.align 8
.Lsix:
	.quad	0x4018000000000000

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# 7th arg (work) is at original %rsp+8.
	# After: push rbp, push rbx, push r12, push r13, push r14, push r15
	# rsp is now original_rsp - 48
	# original_rsp+8 is now at rsp + 56
	movq	(%rsp+56), %r11    # r11 = work
	# Save other args
	movq	%rdi, %r12         # nx
	movq	%rsi, %r13         # ny
	movq	%rdx, %r14         # nz
	movq	%rcx, %r15         # iters
	movq	%r8,  %rbx         # b
	movq	%r9,  %r10         # x

	subq	$64, %rsp
	# Stack layout (from rbp):
	# rbp+8   : saved rbx
	# rbp+16  : saved r12
	# rbp+24  : saved r13
	# rbp+32  : saved r14
	# rbp+40  : saved r15
	# rbp+48  : saved work (r11)
	# rbp+56  : n
	# rbp+64  : byte_off (n*8)
	# rbp+72  : p_ptr
	# rbp+80  : q_ptr
	# rbp+88  : rr (8 bytes)
	# rbp+96  : (padding)

	# n = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	movq	%rax, 56(%rbp)     # n

	# byte_off = n * 8
	movq	%rax, %rax
	shlq	$3, %rax
	movq	%rax, 64(%rbp)     # byte_off

	# p = work + byte_off
	leaq	(%r11, %rax, 1), %rsi
	movq	%rsi, 72(%rbp)     # p_ptr

	# q = work + 2 * byte_off
	leaq	(%r11, %rax, 2), %rdx
	movq	%rdx, 80(%rbp)     # q_ptr

	# -------------------------------------------------------
	# Inline apply(nx, ny, nz, u, v)
	# u = x (r10), v = q (loaded from stack)
	# Registers used for loops:
	#   rax = i, rcx = j, rdx = k, r11 = c (temp)
	#   u_ptr = r8, v_ptr = r9
	# -------------------------------------------------------
	movq	%r10, %r8           # u = x
	movq	80(%rbp), %r9       # v = q
	movq	$0, %rax            # i = 0
.Lapply1_i:
	cmpq	%r12, %rax
	jge	.Lapply1_done
	movq	$0, %rcx            # j = 0
.Lapply1_j:
	cmpq	%r13, %rcx
	jge	.Lapply1_ni
	movq	$0, %rdx            # k = 0
.Lapply1_k:
	cmpq	%r14, %rdx
	jge	.Lapply1_nj
	# c = (i*ny + j)*nz + k
	movq	%rax, %r11
	mulq	%r13
	addq	%rcx, %r11
	mulq	%r14
	addq	%rdx, %r11
	# s = 6.0 * u[c]
	movsd	(%r8, %r11, 8), %xmm0
	movsd	.Lsix(%rip), %xmm1
	mulsd	%xmm1, %xmm0

	# if (i > 0) s -= u[c - ny*nz]
	testq	%rax, %rax
	jle	.Lapply1_skip_iminus
	movq	%r13, %r15          # r15 = ny
	mulq	%r14                # r15 = ny*nz
	movq	%r11, %rax
	subq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lapply1_after_iminus
.Lapply1_skip_iminus:
	# if (i < nx-1) s -= u[c + ny*nz]
	movq	%r12, %r15
	decq	%r15
	cmpq	%rax, %r15
	jge	.Lapply1_after_iminus
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	addq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply1_after_iminus:

	# if (j > 0) s -= u[c - nz]
	testq	%rcx, %rcx
	jle	.Lapply1_skip_jminus
	movq	%r11, %rax
	subq	%r14, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lapply1_after_jminus
.Lapply1_skip_jminus:
	# if (j < ny-1) s -= u[c + nz]
	movq	%r13, %r15
	decq	%r15
	cmpq	%rcx, %r15
	jge	.Lapply1_after_jminus
	movq	%r11, %rax
	addq	%r14, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply1_after_jminus:

	# if (k > 0) s -= u[c - 1]
	testq	%rdx, %rdx
	jle	.Lapply1_skip_kminus
	movq	%r11, %rax
	decq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lapply1_after_kminus
.Lapply1_skip_kminus:
	# if (k < nz-1) s -= u[c + 1]
	movq	%r14, %r15
	decq	%r15
	cmpq	%rdx, %r15
	jge	.Lapply1_after_kminus
	movq	%r11, %rax
	incq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply1_after_kminus:

	movsd	%xmm0, (%r9, %r11, 8)
	incq	%rdx
	jmp	.Lapply1_k
.Lapply1_nj:
	incq	%rcx
	jmp	.Lapply1_j
.Lapply1_ni:
	incq	%rax
	jmp	.Lapply1_i
.Lapply1_done:

	# -------------------------------------------------------
	# r[i] = b[i] - q[i]; p[i] = r[i]
	# r = work (r11), b = rbx, q = [80(%rbp)], p = [72(%rbp)]
	# n = [56(%rbp)]
	# -------------------------------------------------------
	movq	56(%rbp), %rax     # n
	movq	72(%rbp), %rcx     # p_ptr
	movq	80(%rbp), %rdx     # q_ptr
	movq	%rbx, %r8          # b
	movq	%r11, %r9          # r = work
	movq	$0, %rsi
.Lrp_loop:
	cmpq	%rax, %rsi
	jge	.Lrp_done
	movsd	(%r8, %rsi, 8), %xmm0
	movsd	(%rdx, %rsi, 8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%r9, %rsi, 8)    # r[i]
	movsd	%xmm0, (%rcx, %rsi, 8)   # p[i]
	incq	%rsi
	jmp	.Lrp_loop
.Lrp_done:

	# -------------------------------------------------------
	# rr = dot(n, r, r)
	# -------------------------------------------------------
	movq	56(%rbp), %rax
	movq	%r11, %r8          # r = work
	movsd	$0.0, %xmm0
	movq	$0, %rsi
.Ldot_rr1:
	cmpq	%rax, %rsi
	jge	.Ldot_rr1_done
	movsd	(%r8, %rsi, 8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rsi
	jmp	.Ldot_rr1
.Ldot_rr1_done:
	movsd	%xmm0, 88(%rbp)   # store rr
	movsd	%xmm0, %xmm15     # keep in xmm15

	# -------------------------------------------------------
	# Main CG loop
	# -------------------------------------------------------
	movq	%r15, %rsi         # iteration counter
	cmpq	$0, %rsi
	je	.Lcg_done

.Lcg_iter:
	decq	%rsi

	# apply(nx, ny, nz, p, q)
	# u = p = [72(%rbp)], v = q = [80(%rbp)]
	movq	72(%rbp), %r8
	movq	80(%rbp), %r9
	movq	$0, %rax
.Lapply2_i:
	cmpq	%r12, %rax
	jge	.Lapply2_done
	movq	$0, %rcx
.Lapply2_j:
	cmpq	%r13, %rcx
	jge	.Lapply2_ni
	movq	$0, %rdx
.Lapply2_k:
	cmpq	%r14, %rdx
	jge	.Lapply2_nj
	movq	%rax, %r11
	mulq	%r13
	addq	%rcx, %r11
	mulq	%r14
	addq	%rdx, %r11
	movsd	(%r8, %r11, 8), %xmm0
	movsd	.Lsix(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	testq	%rax, %rax
	jle	.Lapply2_skip_iminus
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	subq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lapply2_after_iminus
.Lapply2_skip_iminus:
	movq	%r12, %r15
	decq	%r15
	cmpq	%rax, %r15
	jge	.Lapply2_after_iminus
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	addq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply2_after_iminus:
	testq	%rcx, %rcx
	jle	.Lapply2_skip_jminus
	movq	%r11, %rax
	subq	%r14, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lapply2_after_jminus
.Lapply2_skip_jminus:
	movq	%r13, %r15
	decq	%r15
	cmpq	%rcx, %r15
	jge	.Lapply2_after_jminus
	movq	%r11, %rax
	addq	%r14, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply2_after_jminus:
	testq	%rdx, %rdx
	jle	.Lapply2_skip_kminus
	movq	%r11, %rax
	decq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lapply2_after_kminus
.Lapply2_skip_kminus:
	movq	%r14, %r15
	decq	%r15
	cmpq	%rdx, %r15
	jge	.Lapply2_after_kminus
	movq	%r11, %rax
	incq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply2_after_kminus:
	movsd	%xmm0, (%r9, %r11, 8)
	incq	%rdx
	jmp	.Lapply2_k
.Lapply2_nj:
	incq	%rcx
	jmp	.Lapply2_j
.Lapply2_ni:
	incq	%rax
	jmp	.Lapply2_i
.Lapply2_done:

	# alpha = rr / dot(p, q)
	movq	56(%rbp), %rax
	movq	72(%rbp), %r8      # p
	movq	80(%rbp), %r9      # q
	movsd	$0.0, %xmm1
	movq	$0, %rsi
.Ldot_pq:
	cmpq	%rax, %rsi
	jge	.Ldot_pq_done
	movsd	(%r8, %rsi, 8), %xmm2
	movsd	(%r9, %rsi, 8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	incq	%rsi
	jmp	.Ldot_pq
.Ldot_pq_done:
	# alpha = rr / dpq
	movsd	88(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, %xmm14     # alpha in xmm14

	# x[i] += alpha * p[i]; r[i] -= alpha * q[i]
	movq	%r10, %rax         # x
	movq	%r11, %rcx        # r = work
	movq	72(%rbp), %rdx     # p
	movq	80(%rbp), %r8      # q
	movq	56(%rbp), %r9      # n
	movq	$0, %rsi
.Lxru_loop:
	cmpq	%r9, %rsi
	jge	.Lxru_done
	movsd	(%rdx, %rsi, 8), %xmm2
	mulsd	%xmm14, %xmm2     # alpha * p[i]
	movsd	(%rax, %rsi, 8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%rax, %rsi, 8)   # x[i] += ...

	movsd	(%r8, %rsi, 8), %xmm2
	mulsd	%xmm14, %xmm2     # alpha * q[i]
	movsd	(%rcx, %rsi, 8), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%rcx, %rsi, 8)   # r[i] -= ...
	incq	%rsi
	jmp	.Lxru_loop
.Lxru_done:

	# rr_new = dot(r, r)
	movq	56(%rbp), %rax
	movq	%r11, %r8
	movsd	$0.0, %xmm0
	movq	$0, %rsi
.Ldot_rr2:
	cmpq	%rax, %rsi
	jge	.Ldot_rr2_done
	movsd	(%r8, %rsi, 8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rsi
	jmp	.Ldot_rr2
.Ldot_rr2_done:

	# beta = rr_new / rr
	movsd	88(%rbp), %xmm1
	divsd	%xmm1, %xmm0      # beta
	movsd	%xmm0, %xmm13     # beta in xmm13

	# rr = rr_new
	movsd	%xmm0, 88(%rbp)
	movsd	%xmm0, %xmm15

	# p[i] = r[i] + beta * p[i]
	movq	%r11, %rax         # r = work
	movq	72(%rbp), %rcx     # p
	movq	56(%rbp), %rdx     # n
	movq	$0, %rsi
.Lpup_loop:
	cmpq	%rdx, %rsi
	jge	.Lpup_done
	movsd	(%rax, %rsi, 8), %xmm1
	movsd	(%rcx, %rsi, 8), %xmm2
	mulsd	%xmm13, %xmm2     # beta * p[i]
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx, %rsi, 8)
	incq	%rsi
	jmp	.Lpup_loop
.Lpup_done:

	cmpq	$0, %rsi
	jle	.Lcg_done
	jmp	.Lcg_iter

.Lcg_done:
	movsd	88(%rbp), %xmm0

	# Epilogue
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size cg, .-cg
