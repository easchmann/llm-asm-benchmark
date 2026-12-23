	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

ni_flattening:
	# Arguments:
	#   rdi = n
	#   rsi = q   (double*)
	#   rdx = flat (double*)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# 7 doubles per cell, index v of cell i:
	#   q[7*(i+2)+v]
	# We'll keep base pointer and compute addresses on the fly.

	# Constants we need:
	# 0.1, 0.85, 0.75, 0.5, 1.0, 1e-99
	# We'll load them into registers as needed.

	vxorpd	%xmm14, %xmm14, %xmm14          # 0.0
	vmovsd	.LC0(%rip), %xmm13               # 0.1
	vmovsd	.LC1(%rip), %xmm12               # 0.85
	vmovsd	.LC2(%rip), %xmm11               # 0.75
	vmovsd	.LC3(%rip), %xmm10               # 0.5
	vmovsd	.LC4(%rip), %xmm9                # 1.0
	vmovsd	.LC5(%rip), %xmm8                # 1e-99

	# Loop index i from 0 to n-1
	xorl	%r8d, %r8d                       # i = 0

.Lloop:
	cmpl	%r8d, %edi
	jle	.Lend

	# Compute addresses for cell i:
	#   base = q + 7*(i+2)
	#   For pressure p: v=4
	#   For x-velocity u: v=1
	#   For gamma: v=5

	movq	%rsi, %rax
	leaq	7(%rax), %rax   # small trick, but will compute properly below

	# More straightforward:
	# p_i = q[7*(i+2)+4]
	# We'll compute pointer arithmetic.

	movq	%rsi, %rax
	movl	%r8d, %ecx
	addl	$2, %ecx
	imulq	$7, %rcx, %rcx
	leaq	(%rax,%rcx,8), %r9          # r9 = &q[7*(i+2)]

	# d1 = |p[i+1] - p[i-1]|
	# p indices: (i+1) and (i-1)
	# Need compute addresses for those:
	movl	%r8d, %r10d
	addl	$3, %r10d                    # i+1 + 2 (offset)
	imulq	$7, %r10, %r10
	leaq	(%rsi,%r10,8), %r10          # &q[7*( (i+1)+2 )]
	vmovsd	4*8(%r10), %xmm0             # p[i+1]

	movl	%r8d, %r11d
	addl	$1, %r11d                    # i-1 + 2
	imulq	$7, %r11, %r11
	leaq	(%rsi,%r11,8), %r11          # &q[7*( (i-1)+2 )]
	vmovsd	4*8(%r11), %xmm1             # p[i-1]

	vsubsd	%xmm1, %xmm0, %xmm0
	vandpd	.Lmask(%rip), %xmm0, %xmm0   # absolute value

	# d2 = |p[i+2] - p[i-2]|
	movl	%r8d, %r10d
	addl	$4, %r10d
	imulq	$7, %r10, %r10
	leaq	(%rsi,%r10,8), %r10
	vmovsd	4*8(%r10), %xmm2             # p[i+2]

	movl	%r8d, %r11d
	addl	$0, %r11d                    # i-2 => +0 offset
	imulq	$7, %r11, %r11
	leaq	(%rsi,%r11,8), %r11
	vmovsd	4*8(%r11), %xmm3             # p[i-2]

	vsubsd	%xmm3, %xmm2, %xmm2
	vandpd	.Lmask(%rip), %xmm2, %xmm2   # ||

	# b = d1 / max(d2, 1e-99)
	vmaxsd	%xmm8, %xmm2, %xmm2
	vdivsd	%xmm2, %xmm0, %xmm1          # xmm1 = b

	# z = d1 / ( gamma[i] * p[i] )
	# gamma[i]: v=5
	vmovsd	5*8(%r9), %xmm2              # gamma[i]
	vmovsd	4*8(%r9), %xmm3              # p[i]
	vmulsd	%xmm2, %xmm3, %xmm2          # gamma * p
	vdivsd	%xmm2, %xmm0, %xmm2          # z

	# a = max(0, min(1, (0.85 - b) / 0.10))
	vsubsd	%xmm1, %xmm12, %xmm1         # 0.85 - b
	vdivsd	%xmm13, %xmm1, %xmm1         # / 0.1
	vmaxsd	%xmm14, %xmm1, %xmm1         # max(0, ...)
	vminss	%xmm9, %xmm1, %xmm1          # min(1, ...) (note: single precision but fine)

	# initialize f = 1
	vmovsd	%xmm9, %xmm3                 # f = 1.0

	# if u[i+1] < u[i]:
	#   f = max(a, min(1, (0.75 - z)/0.5))
	# u indices: v=1
	movl	%r8d, %r10d
	addl	$3, %r10d                    # (i+1)+2
	imulq	$7, %r10, %r10
	leaq	(%rsi,%r10,8), %r10
	vmovsd	1*8(%r10), %xmm4             # u[i+1]

	vmovsd	1*8(%r9), %xmm5              # u[i]

	vcmpltpd	%xmm5, %xmm4, %xmm6      # compare u[i+1] < u[i]
	# Only perform the calculation if true. Use vtestpd or jcc.

	# Actually use scalar comparison:
	vucomisd	%xmm5, %xmm4
	jnb	.Lno_update

	# compute (0.75 - z)/0.5
	vsubsd	%xmm2, %xmm11, %xmm2         # 0.75 - z
	vdivsd	%xmm10, %xmm2, %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2          # max(a, ...)
	vminss	%xmm9, %xmm2, %xmm2          # min(1, ...)
	vmovsd	%xmm2, %xmm3                 # f = result

.Lno_update:
	# flat[i] = min(1, f)
	vminss	%xmm9, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%r8,8)

	# increment i
	incl	%r8d
	jmp	.Lloop

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.LC0:	.double	0.1
.LC1:	.double	0.85
.LC2:	.double	0.75
.LC3:	.double	0.5
.LC4:	.double	1.0
.LC5:	.double	1e-99
.Lmask:
	.long	0xffffffff, 0x7fffffff   # double absolute value mask (first 8 bytes)
	.long	0, 0                       # padding for 16-byte
	.size	ni_flattening, .-ni_flattening
