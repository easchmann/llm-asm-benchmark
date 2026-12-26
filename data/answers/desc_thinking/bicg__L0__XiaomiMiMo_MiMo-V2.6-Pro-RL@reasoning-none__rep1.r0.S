	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# --- Registers ---
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = s
	# r8  = q
	# r9  = p
	# 16(%rsp) = r  (points to caller's stack; after pushes it shifts)

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# After 4 pushes of 8 bytes = 32 bytes pushed, r is at 48(%rsp)
	movq	16+32(%rsp), %r13   # r13 = r

	movq	%rdi, %r12          # r12 = m
	movq	%rsi, %r14          # r14 = n

	# Save pointer to s in r8 temporarily? No, r8 is q. Use extra reg.
	# We need to keep: A(%rbx), s, q, p(%r9), r(%r13), m(%r12), n(%r14)

	# We only have %rbx, %r12, %r13, %r14 pushed. Use %rdi, %rsi, %rdx,
	# %rcx, %r8 directly to hold s, q, A etc.
	# The m and n values are kept in r12, r14.

	movq	%rdx, %rbx          # rbx = A
	# rcx = s, r8 = q, r9 = p

	# --- Zero s: m doubles starting at (rcx) ---
	xorq	%rsi, %rsi          # rsi = i = 0
.Lzero_s_loop:
	cmpq	%rsi, %r12
	jle	.Lzero_s_done

	# Check for 4-wide chunk
	movq	%r12, %rdx
	subq	%rsi, %rdx
	cmpq	$4, %rdx
	jl	.Lzero_s_2or1

	vpxor	%ymm0, %ymm0, %ymm0
	movq	%rsi, %rdx
	salq	$3, %rdx
	addq	%rcx, %rdx
	vmovupd	%ymm0, (%rdx)       # zero 4 doubles
	addq	$4, %rsi
	jmp	.Lzero_s_loop

.Lzero_s_2or1:
	cmpq	$2, %rdx
	jl	.Lzero_s_1

	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rsi, %rdx
	salq	$3, %rdx
	addq	%rcx, %rdx
	vmovupd	%xmm0, (%rdx)       # zero 2 doubles
	addq	$2, %rsi
	jmp	.Lzero_s_loop

.Lzero_s_1:
	movq	%rsi, %rdx
	salq	$3, %rdx
	addq	%rcx, %rdx
	vpxor	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)       # zero 1 double
	addq	$1, %rsi
	jmp	.Lzero_s_loop

.Lzero_s_done:
	vzeroupper

	# --- Main loop over rows (i) ---
	xorq	%rsi, %rsi          # rsi = i = 0
.Louter_loop:
	cmpq	%rsi, %r14
	jle	.Ldone

	# Set q[i] = 0.0
	movq	%rsi, %rdx
	salq	$3, %rdx
	addq	%r8, %rdx
	vpxor	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	# Load r[i] once into xmm1
	movq	%r13, %rdi
	salq	$3, %rdi
	# We need (r13 + i*8); r13 is base of r.
	# Compute: r + i*8
	# NOTE: r13 = base of r, so:
	leaq	(%r13,%rsi,8), %rdi
	vmovsd	(%rdi), %xmm1       # xmm1 = r[i]

	# Inner loop over j = 0..m-1
	xorq	%rdi, %rdi          # rdi = j = 0
.Linner_loop:
	cmpq	%rdi, %r12
	jle	.Linner_done

	# Compute A[i*m + j] address: rbx + (i*m + j)*8
	# rsi = i, rdi = j
	# (i*m + j)*8 = i*m*8 + j*8
	movq	%rsi, %rax
	imulq	%r12, %rax
	addq	%rdi, %rax
	salq	$3, %rax
	addq	%rbx, %rax
	vmovsd	(%rax), %xmm0       # xmm0 = A[i*m+j]

	# s[j] += r[i] * A[i*m+j]
	leaq	(%rcx,%rdi,8), %rdx
	vmulsd	%xmm0, %xmm1, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm3
	vmovsd	%xmm3, (%rdx)

	# q[i] += A[i*m+j] * p[j]
	leaq	(%r9,%rdi,8), %rdx
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm3
	vmovsd	(%r8,%rsi,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm3
	vmovsd	%xmm3, (%r8,%rsi,8)

	addq	$1, %rdi
	jmp	.Linner_loop

.Linner_done:
	addq	$1, %rsi
	jmp	.Louter_loop

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
