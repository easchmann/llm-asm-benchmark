	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# tsteps in rdi, n in rsi, A in rdx, B in rcx
	# Convert to number of half-steps: 2 * tsteps
	movq	%rdi, %rax
	salq	$1, %rax          # rax = 2 * tsteps
	movq	%rax, %rdi        # rdi = remaining half-steps

	# r8 = end of vector part: 1 + ((n - 2) & -4)
	# r9 = n - 1 (end of interior)
	leaq	-2(%rsi), %rax    # n - 2
	andq	$-4, %rax         # (n-2) & -4
	leaq	1(%rax), %r8      # r8 = 1 + ((n-2) & -4)
	leaq	-1(%rsi), %r9     # r9 = n - 1

	# Broadcast 3.0 into ymm2
	vmovsd	.LLC0(%rip), %xmm0
	vbroadcastsd	%xmm0, %ymm2

	# Outer loop over half-steps
.Louter:
	cmpq	$0, %rdi
	je	.Ldone

	# Vector part: i from 1 while i < r8, step 4
	movq	$1, %rax          # rax = i
	cmpq	%r8, %rax
	jae	.Lscalar

.Lvecloop:
	# i = rax
	# src[i-1..i+2] is at src + 8*(i-1) = rdx + 8*rax - 8
	# src[i..i+3]   is at src + 8*i     = rdx + 8*rax
	# src[i+1..i+4] is at src + 8*(i+1) = rdx + 8*rax + 8
	# dst[i..i+3]   is at dst + 8*i     = rcx + 8*rax

	vmovupd	-8(%rdx,%rax,8), %ymm0   # src[i-1..i+2]
	vmovupd	(%rdx,%rax,8), %ymm1       # src[i..i+3]
	vaddpd	%ymm0, %ymm1, %ymm1        # ymm1 = src[i-1..i+2] + src[i..i+3]
	vaddpd	8(%rdx,%rax,8), %ymm1, %ymm1  # wait, need src[i+1..i+4]
	# Let me redo:
	# ymm0 = src[i-1..i+2]
	# ymm1 = src[i..i+3]
	# Need src[i+1..i+4]
	vaddpd	%ymm0, %ymm1, %ymm1        # sum1 = src[i-1..i+2] + src[i..i+3]
	vmovupd	8(%rdx,%rax,8), %ymm0     # ymm0 = src[i+1..i+4]
	vaddpd	%ymm0, %ymm1, %ymm1        # total = src[i-1..i+2] + src[i..i+3] + src[i+1..i+4]
	vdivpd	%ymm2, %ymm1, %ymm1        # total / 3.0
	vmovupd	%ymm1, (%rcx,%rax,8)      # store to dst[i..i+3]

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvecloop

.Lscalar:
	# Scalar part: i from rax to r9-1 (i < n-1)
	# rax may be r8 (end of vector) or 1 if no vector part
	# Actually if vector ran, rax = r8. If no vector, rax = 1.
	# We need to process i while i < r9 (i.e., i <= n-2)

.Lscalarloop:
	cmpq	%r9, %rax
	jge	.Lafter_scalar

	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	movq	%rax, %r10       # save i (r10 is caller-saved)
	movq	%rax, %r11
	decq	%r11             # r11 = i-1
	movq	%rax, %r12
	incl	%r12             # r12 = i+1

	movsd	(%rdx,%r11,8), %xmm0   # src[i-1]
	addsd	(%rdx,%r10,8), %xmm0    # + src[i]
	addsd	(%rdx,%r12,8), %xmm0    # + src[i+1]
	divsd	.LLC0(%rip), %xmm0      # / 3.0
	movsd	%xmm0, (%rcx,%r10,8)   # dst[i] = ...

	incl	%rax
	jmp	.Lscalarloop

.Lafter_scalar:
	# Swap source and destination
	xchgl	%edx, %ecx

	# Decrement half-step counter
	decq	%rdi
	jmp	.Louter

.Ldone:
	# After even number of half-steps, pointers are back to A and B
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d

	.section .rodata
.LLC0:
	.long	1065353216
	.long	0
	.align 4
	# 3.0 as double: 0x4008000000000000
	.quad	0x4008000000000000

	.section .note.GNU-stack,"",@progbits
