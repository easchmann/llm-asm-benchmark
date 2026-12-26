	.file	"nrm2.S"
	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
.LFB0:
	.cfi_startproc
	pushq	%rbp
	.cfi_def_cfa_offset 16
	.cfi_offset 6, -16
	movq	%rsp, %rbp
	.cfi_def_cfa_register 5
	# %rdi = n, %rsi = x
	movq	%rdi, %rax          # save n
	movq	%rsi, %rcx          # pointer to x

	# Load scalar 0.0 into xmm0
	pxor	%xmm0, %xmm0        # xmm0 = 0.0

	# Handle the case where n is small or not a multiple of 8
	# We'll process in chunks of 8 doubles at a time using SSE2 (128-bit) or AVX (256-bit)
	# Let's use SSE2 for portability, processing 8 elements at a time
	# Actually, SSE2 has 128-bit registers, so we can load 2 doubles at a time.
	# Let's use AVX for 256-bit registers to load 4 doubles at a time.
	# But let's keep it simple with SSE2: 2 doubles per load.

	# Actually, let me think about this more carefully.
	# SSE2: 128 bits = 2 doubles
	# AVX: 256 bits = 4 doubles
	# AVX2: 256 bits = 4 doubles (same as AVX for gather/scatter, but for simple loads it's the same)

	# Let's use a simple approach with SSE2, unrolling by 8 (4 loads of 2 doubles each)
	# Actually, let's just do a basic loop with SSE2.

	# Clear accumulator (xmm0 already has 0.0)
	# We need an auxiliary register for the product sum
	# We'll use xmm1 as a temporary accumulator

	# Save n in %rax, x pointer in %rcx
	# Loop counter in %rbx (remaining elements)
	movq	%rax, %rbx          # rbx = n (remaining)

	# Check if n < 8, handle scalar part first
	cmpq	$8, %rbx
	jl	.Lscalar_end
	jmp	.Lvector_start

.Lscalar_loop:
	movsd	(%rcx), %xmm1       # xmm1 = x[i]
	addq	$8, %rcx              # rcx += 8
	mulsd	%xmm1, %xmm1        # xmm1 = x[i]*x[i]
	addsd	%xmm1, %xmm0        # xmm0 += x[i]*x[i]
	decq	%rbx
	jnz	.Lscalar_loop

.Lscalar_end:
	# Now handle the vector part (groups of 8)
.Lvector_start:
	cmpq	$8, %rbx
	jl	.Lvector_done

.Lvector_loop:
	# Load 4 chunks of 2 doubles each
	movupd	(%rcx), %xmm1         # xmm1 = x[0], x[1]
	movupd	8(%rcx), %xmm2        # xmm2 = x[2], x[3]
	movupd	16(%rcx), %xmm3        # xmm3 = x[4], x[5]
	movupd	24(%rcx), %xmm4        # xmm4 = x[6], x[7]

	# Square each
	mulpd	%xmm1, %xmm1
	mulpd	%xmm2, %xmm2
	mulpd	%xmm3, %xmm3
	mulpd	%xmm4, %xmm4

	# Add all to xmm0
	addpd	%xmm1, %xmm2
	addpd	%xmm3, %xmm4
	addpd	%xmm2, %xmm4
	addpd	%xmm4, %xmm0

	# Advance pointer and decrement counter
	addq	$64, %rcx              # 8 doubles * 8 bytes = 64 bytes
	subq	$8, %rbx
	jmp	.Lvector_loop

.Lvector_done:
	# Now handle the remaining scalar elements
	cmpq	$0, %rbx
	jle	.Lsqrt

.Lscalar_tail:
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	decq	%rbx
	jnz	.Lscalar_tail

.Lsqrt:
	sqrtsd	%xmm0, %xmm0        # xmm0 = sqrt(xmm0)

	# Return value in xmm0
	leave
	.cfi_def_cfa 7, 8
	ret
	.cfi_endproc
.LFE0:
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
