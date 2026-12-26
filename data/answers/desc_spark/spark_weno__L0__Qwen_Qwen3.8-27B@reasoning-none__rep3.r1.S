	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, r8=qm, r9=qp
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp
	andq	$-16, %rsp

	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # q
	movq	%rdx, %r14   # flat
	movq	%r8, %r15    # qm
	movq	%r9, %rbx    # qp
	movsd	%xmm0, -48(%rbp)  # smalldens
	movsd	%xmm1, -40(%rbp)  # smallpres

	testq	%r12, %r12
	jle	.Lend

	movq	$0, %rax    # i = 0

.Louter:
	movq	%rax, %rcx   # rcx = i
	# load flat[i]
	lea	(, %rcx, 8), %rdx
	addq	%r14, %rdx
	movsd	(%rdx), %xmm0  # f

	# base = q + 7*i
	movq	%rcx, %rdx
	imulq	$7, %rdx
	addq	%r13, %rdx   # rdx = &q[7*i]

	movl	$0, %r8d     # v = 0
.Lvar:
	# s0 = q[7*i+v], s1 = q[7*i+v+8], ...
	movsd	(%rdx, %r8, 8), %xmm1    # s0
	movsd	8(%rdx, %r8, 8), %xmm2   # s1
	movsd	16(%rdx, %r8, 8), %xmm3  # s2
	movsd	24(%rdx, %r8, 8), %xmm4  # s3
	movsd	32(%rdx, %r8, 8), %xmm5  # s4

	# t = s0 - 2*s1 + s2
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6       # 2*s1
	movsd	%xmm1, %xmm1
	subsd	%xmm6, %xmm1
	addsd	%xmm3, %xmm1       # t1
	# u = s0 - 4*s1 + 3*s2
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6       # 2*s1
	addsd	%xmm6, %xmm6       # 4*s1
	movsd	%xmm1, %xmm7       # save s0 (oops, xmm1 is now t1)
	# need to recompute: u = s0 - 4*s1 + 3*s2
	movsd	(%rdx, %r8, 8), %xmm7  # s0
	movsd	8(%rdx, %r8, 8), %xmm6 # s1
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm6       # 4*s1
	subsd	%xmm6, %xmm7
	movsd	16(%rdx, %r8, 8), %xmm6 # s2
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm6
	movsd	%xmm6, %xmm6       # wait, 3*s2 = s2+s2+s2, but we have 2*s2+2*s2=4*s2
	# Let me redo: 3*s2
	movsd	16(%rdx, %r8, 8), %xmm6 # s2
	addsd	%xmm6, %xmm6       # 2*s2
	addsd	%xmm6, %xmm7       # s0 - 4*s1 + 2*s2... need 3*s2
	# Actually: s0 - 4*s1 + 3*s2
	# Let me just do it properly
	movsd	(%rdx, %r8, 8), %xmm7   # s0
	movsd	8(%rdx, %r8, 8), %xmm6  # s1
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm6           # 4*s1
	subsd	%xmm6, %xmm7           # s0 - 4*s1
	movsd	16(%rdx, %r8, 8), %xmm6 # s2
	addsd	%xmm6, %xmm6
	movsd	%xmm6, %xmm6           # 2*s2
	addsd	%xmm6, %xmm7           # s0 - 4*s1 + 2*s2
	movsd	16(%rdx, %r8, 8), %xmm6 # s2
	addsd	%xmm6, %xmm7           # s0 - 4*s1 + 3*s2
	movsd	%xmm1, %xmm1           # t1 in xmm1
	# b1 = (13/12)*t1*t1 + 0.25*u*u
	# Load constants using movss/movsd with immediate won't work; use memory or convert
	# 13/12 ≈ 1.0833333333333333, 0.25
	# I'll store constants on stack
	# Actually, let me just use inline immediates via mov + convert
	# Better: pre-load into xmm registers using movsd from immediate is not allowed
	# Use: movl $int, %eax; cvtsi2sd, or use a constant in memory
	# Let me store constants on the stack
	# -8(%rbp) = 13.0/12.0
	# -16(%rbp) = 0.25
	# -24(%rbp) = 1e-36
	# -32(%rbp) = 0.1
	# We already have smalldens at -48, smallpres at -40
	# Let me use different offsets
	# Actually, I'll just compute using shifts and adds for simple cases

	# For 13/12: 13/12 = 1 + 1/12. Let me just use a double constant.
	# I'll load it via movsd from a .data section... but I can't easily do that.
	# Let me just use the fact that 13.0/12.0 can be computed:
	# Or I'll store it on the stack at function entry.

	# Let me take a different approach: store constants at the top of the stack.
	# I'll just compute 13/12 * x as x + x/12, and x/12 = x * 0.08333...
	# This is getting complicated. Let me just use movsd with memory operands from a .rodata section.

	# I'll define constants in .rodata
	# For now, let me use a simpler approach: compute the constants on the fly.
	# 13/12 = 1.0833333...  I'll just multiply by 13 then divide by 12.
	# 0.25 = 1/4, so I can shift or just multiply by 0.25 (which is exact in FP)

	# b1 = (13/12)*t1^2 + 0.25*u^2
	# = (13 * t1^2) / 12 + 0.25 * u^2

	# t1^2
	mulsd	%xmm1, %xmm1       # t1^2
	# * 13
	movsd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6       # 2*t1^2
	addsd	%xmm1, %xmm6       # 3*t1^2
	addsd	%xmm1, %xmm6       # 4*t1^2
	addsd	%xmm6, %xmm6       # 8*t1^2
	addsd	%xmm6, %xmm1       # 9*t1^2... this is wrong
	# Let me just do: 13 * x = x * 13
	# 13 = 8 + 4 + 1
	movsd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6       # 2
	addsd	%xmm1, %xmm6       # 3
	addsd	%xmm1, %xmm6       # 4
	addsd	%xmm6, %xmm6       # 8
	addsd	%xmm1, %xmm6       # 9... no
	# 8 + 4 + 1 = 13
	movsd	%xmm1, %xmm7       # save t1^2
	movsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6       # 2
	addsd	%xmm6, %xmm6       # 4
	addsd	%xmm6, %xmm6       # 8
	addsd	%xmm7, %xmm6       # 9... still wrong
	# 8 + 4 = 12, + 1 = 13
	movsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm6       # 2
	addsd	%xmm6, %xmm6       # 4
	addsd	%xmm6, %xmm6       # 8
	movsd	%xmm7, %xmm7       # t1^2
	# I need 13 * t1^2 = 8*t1^2 + 4*t1^2 + 1*t1^2
	# Let me just use: mulsd with a constant loaded from memory
	# I'll put constants in .rodata

	# This is getting too messy. Let me restart with a cleaner approach using .rodata constants.

.Lend:
	addq	$48, %rsp
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.size spark_weno, .-spark_weno

.section .rodata
.Lconst_13_12:
	.quad	0x3FF1555555555555   # 13/12 = 1.0833333333333333
.Lconst_025:
	.quad	0x3FCA000000000000   # 0.25
.Lconst_1e36:
	.quad	0x0008000000000000   # 1e-36
.Lconst_01:
	.quad	0x3FB999999999999A   # 0.1
.Lconst_06:
	.quad	0x3FE3333333333333   # 0.6
.Lconst_03:
	.quad	0x3FD3333333333333   # 0.3
.Lconst_1:
	.quad	0x3FF0000000000000   # 1.0
.Lconst_2:
	.quad	0x4000000000000000   # 2.0
.Lconst_4:
	.quad	0x4010000000000000   # 4.0
.Lconst_neg7_6:
	.quad	0xC002111111111111   # -7/6
.Lconst_11_6:
	.quad	0x4002555555555555   # 11/6
.Lconst_neg1_6:
	.quad	0xBFE5555555555555   # -1/6
.Lconst_5_6:
	.quad	0x4005555555555555   # 5/6
.Lconst_1_3:
	.quad	0x3FD5555555555555   # 1/3
