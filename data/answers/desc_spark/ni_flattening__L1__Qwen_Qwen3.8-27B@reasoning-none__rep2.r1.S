	.text
	.globl ni_flattening
	.type ni_flattening, @function

	# void ni_flattening(long n, const double *q, double *flat)
	# rdi = n, rsi = q, rdx = flat
	#
	# Memory layout:
	# q[7*(i+2)+v] for cell i, field v
	# field 0: density, 1: x-velocity (u), 2: y-velocity, 3: z-velocity
	# field 4: pressure (p), 5: gamma, 6: internal energy
	#
	# For each cell i = 0..n-1:
	#   d1 = |p[i+1] - p[i-1]|
	#   d2 = |p[i+2] - p[i-2]|
	#   b  = d1 / max(d2, 1e-99)
	#   z  = d1 / (gamma[i] * p[i])
	#   a  = max(0, min(1, (0.85 - b) / 0.10))
	#   f  = 1
	#   if u[i+1] < u[i]:
	#       f = max(a, min(1, (0.75 - z) / 0.50))
	#   flat[i] = min(1, f)

ni_flattening:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12          # r12 = n
	movq    %rsi, %r13          # r13 = q
	movq    %rdx, %r14          # r14 = flat

	# Load constants
	movsd   .LCPI0(%rip), %xmm0  # 1e-99
	movsd   .LCPI1(%rip), %xmm1  # 0.85
	movsd   .LCPI2(%rip), %xmm2  # 0.10
	movsd   .LCPI3(%rip), %xmm3  # 0.75
	movsd   .LCPI4(%rip), %xmm4  # 0.50
	movsd   .LCPI5(%rip), %xmm5  # 1.0
	movsd   .LCPI6(%rip), %xmm6  # 0.0

	movq    %r12, %rcx          # rcx = n (for loop bound)
	movq    $0, %rbx             # rbx = i = 0

	jmp     .Lloop_check

.Lloop_body:
	# i is in %rbx
	# Compute offsets for cells i-2, i-1, i, i+1, i+2
	# offset(cell j) = 56 * (j + 2) bytes

	# cell i: 56*(i+2)
	leaq    2(%rbx), %rax
	imulq   $56, %rax
	movq    %rax, %r15          # r15 = offset for cell i

	# p[i] = q[7*(i+2)+4] = q + 56*(i+2) + 32
	movsd   32(%r13, %r15, 1), %xmm7    # p[i]
	# gamma[i] = q[7*(i+2)+5] = q + 56*(i+2) + 40
	movsd   40(%r13, %r15, 1), %xmm8    # gamma[i]
	# u[i] = q[7*(i+2)+1] = q + 56*(i+2) + 8
	movsd   8(%r13, %r15, 1), %xmm9     # u[i]

	# cell i-1: 56*(i+1)
	leaq    1(%rbx), %rax
	imulq   $56, %rax
	# p[i-1] = q + 56*(i+1) + 32
	movsd   32(%r13, %rax, 1), %xmm10    # p[i-1]

	# cell i+1: 56*(i+3)
	leaq    3(%rbx), %rax
	imulq   $56, %rax
	# p[i+1] = q + 56*(i+3) + 32
	movsd   32(%r13, %rax, 1), %xmm11    # p[i+1]
	# u[i+1] = q + 56*(i+3) + 8
	movsd   8(%r13, %rax, 1), %xmm12     # u[i+1]

	# cell i-2: 56*i
	movq    %rbx, %rax
	imulq   $56, %rax
	# p[i-2] = q + 56*i + 32
	movsd   32(%r13, %rax, 1), %xmm13    # p[i-2]

	# cell i+2: 56*(i+4)
	leaq    4(%rbx), %rax
	imulq   $56, %rax
	# p[i+2] = q + 56*(i+4) + 32
	movsd   32(%r13, %rax, 1), %xmm14    # p[i+2]

	# d1 = |p[i+1] - p[i-1]|
	subsd   %xmm10, %xmm11
	movsd   %xmm11, %xmm15
	andpd   .Labs_mask(%rip), %xmm15      # xmm15 = d1

	# d2 = |p[i+2] - p[i-2]|
	subsd   %xmm13, %xmm14
	movsd   %xmm14, %xmm10
	andpd   .Labs_mask(%rip), %xmm10      # xmm10 = d2

	# b = d1 / max(d2, 1e-99)
	movsd   %xmm10, %xmm13
	maxsd   %xmm0, %xmm13                 # max(d2, 1e-99)
	movsd   %xmm15, %xmm14
	divsd   %xmm13, %xmm14                # xmm14 = b

	# z = d1 / (gamma[i] * p[i])
	mulsd   %xmm8, %xmm7                  # gamma[i] * p[i]
	divsd   %xmm7, %xmm15                 # xmm15 = z

	# a = max(0, min(1, (0.85 - b) / 0.10))
	# (0.85 - b) / 0.10
	movsd   %xmm1, %xmm10
	subsd   %xmm14, %xmm10                # 0.85 - b
	divsd   %xmm2, %xmm10                 # (0.85 - b) / 0.10

	# min(1, xmm10)
	movsd   %xmm5, %xmm11
	minsd   %xmm10, %xmm11                # min(1, (0.85-b)/0.10)

	# max(0, xmm11)
	maxsd   %xmm6, %xmm11                 # xmm11 = a

	# f = 1
	movsd   %xmm5, %xmm7                  # f = 1.0

	# if u[i+1] < u[i]:
	# u[i+1] in xmm12, u[i] in xmm9
	comisd  %xmm9, %xmm12
	jae     .Lno_update                   # if u[i+1] >= u[i], skip

	# f = max(a, min(1, (0.75 - z) / 0.50))
	# (0.75 - z) / 0.50
	movsd   %xmm3, %xmm10
	subsd   %xmm15, %xmm10                # 0.75 - z
	divsd   %xmm4, %xmm10                 # (0.75 - z) / 0.50

	# min(1, xmm10)
	movsd   %xmm5, %xmm12
	minsd   %xmm10, %xmm12                # min(1, (0.75-z)/0.50)

	# max(a, xmm12)
	maxsd   %xmm11, %xmm12                # xmm12 = max(a, min(1, ...))
	movsd   %xmm12, %xmm7                 # f = xmm12

.Lno_update:
	# flat[i] = min(1, f)
	movsd   %xmm5, %xmm10
	minsd   %xmm7, %xmm10                 # min(1, f)

	# Store to flat[i]
	movq    %rbx, %rax
	imulq   $8, %rax
	movsd   %xmm10, (%r14, %rax, 1)

.Lloop_check:
	addq    $1, %rbx
	cmpq    %rcx, %rbx
	jl      .Lloop_body

	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rbx
	popq    %rbp
	ret

	.size ni_flattening, .-ni_flattening

	.section .rodata
	.align 8
.LCPI0:
	.long   0x0, 0x0
	.long   0x0, 0x4468B63BC009F7A0       # 1e-99
.LCPI1:
	.long   0x0, 0x0
	.long   0x0, 0x3FE58B9000000000       # 0.85
.LCPI2:
	.long   0x0, 0x0
	.long   0x0, 0x3FB999999999999A       # 0.10
.LCPI3:
	.long   0x0, 0x0
	.long   0x0, 0x3FE8000000000000       # 0.75
.LCPI4:
	.long   0x0, 0x0
	.long   0x0, 0x3FE0000000000000       # 0.50
.LCPI5:
	.long   0x0, 0x0
	.long   0x0, 0x3FF0000000000000       # 1.0
.LCPI6:
	.long   0x0, 0x0
	.long   0x0, 0x0                        # 0.0
.Labs_mask:
	.long   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.text
