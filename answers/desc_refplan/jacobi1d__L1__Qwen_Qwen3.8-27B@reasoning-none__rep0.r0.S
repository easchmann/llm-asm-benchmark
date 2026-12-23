	.text
	.globl jacobi1d
	.type jacobi1d, @function

	# Constant 3.0 as a ymm (4 doubles) in rodata
	.section .rodata
	.align 32
	.globl _LC0
_LC0:
	.long	0, 0, 0, 0
	.long	0, 0, 0, 1065353216
	.long	0, 0, 0, 1065353216
	.long	0, 0, 0, 1065353216
	.long	0, 0, 0, 1065353216

	.section .text

jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Save n, A, B somewhere? We'll use rsi for n, rdx for src, rcx for dst.
	# We need 2*tsteps iterations.
	movq	%rdi, %r11	# r11 = tsteps
	leaq	(%rdi, %rdi), %rdi  # rdi = 2 * tsteps

	# Broadcast 3.0 to ymm2
	vbroadcastsd	_LC0(%rip), %ymm2

	# r8 = end of vector part: 1 + ((n - 2) & -4)
	# n is in rsi
	leaq	-2(%rsi), %r8   # r8 = n - 2
	movq	%r8, %r9
	andq	$-4, %r9         # r9 = (n-2) & -4
	leaq	1(%r9), %r8      # r8 = 1 + ((n-2) & -4)

	# r9 = n - 1 (end of interior, exclusive)
	decq	%rsi             # rsi = n - 1

	# Main loop: rdi iterations
.Lhalf:
	# Vector part: i from 1 while i < r8, step 4
	movq	$1, %rax
	cmpq	%r8, %rax
	ja	.Lskip_vec

.Lvec_loop:
	# src = rdx, dst = rcx
	# i = rax
	# src + 8*(i-1) = rdx + 8*rax - 8
	movq	%rax, %r10
	shlq	$3, %r10
	subq	$8, %r10
	# Load src[i-1..i+2]: src + 8*i - 8
	vmovupd	(%rdx, %r10), %ymm0
	# Load src[i..i+3]: src + 8*i
	# r10 + 8
	vmovupd	8(%rdx, %r10), %ymm1
	# Load src[i+1..i+4]: src + 8*i + 8
	vmovupd	16(%rdx, %r10), %ymm3
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	# Store to dst + 8*i = rcx + r10 + 8
	vmovupd	8(%rcx, %r10), %ymm0
	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvec_loop
.Lskip_vec:

	# Scalar part: i from rax while i < rsi (n-1)
	# Note: rax might be >= r8, but we need to start scalar from max(rax, 1)
	# Actually, if r8 > 1, rax = r8 after vector loop. If r8 <= 1, rax = 1.
	# We need i from 1 to n-2 inclusive, i.e., i < n-1 = rsi.
	# If rax < 1, set to 1. But rax starts at 1, so it's fine.
	cmpq	%rsi, %rax
	jae	.Lend_half

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	movq	%rax, %r10
	shlq	$3, %r10
	# src + 8*i
	# Load src[i-1], src[i], src[i+1]
	vmovsd	-8(%rdx, %r10), %xmm0
	vmovsd	(%rdx, %r10), %xmm1
	vmovsd	8(%rdx, %r10), %xmm3
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx, %r10)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lscalar_loop
.Lend_half:

	# Swap rdx and rcx
	xchgl	%rdx, %rcx
	decq	%rdi
	jg	.Lhalf

	vzeroupper
	ret

	.section .note.GNU-stack,"",@progbits
