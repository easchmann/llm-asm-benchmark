	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# On entry: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 56(%rsp)=r
	# After 5 pushes: r at 48(%rsp)

	movq	48(%rsp), %r15        # r15 = r
	movq	%rdi, %r12            # r12 = m
	movq	%rsi, %r14            # r14 = n
	movq	%rdx, %rbx            # rbx = A
	# rcx = s, r8 = q, r9 = p

	# ---- Zero s[0..m-1] ----
	xorl	%eax, %eax
	testq	%r12, %r12
	jle	.Lzero_s_done
.Lzero_s:
	vmovsd	.Lzero(%rip), %xmm0
	movq	%r12, %rdx
	subq	%rax, %rdx
	cmpq	$4, %rdx
	jl	.Lzero_s_tail
	vpxor	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_s
.Lzero_s_tail:
	cmpq	$0, %rdx
	je	.Lzero_s_done
	movq	%rax, %rdi
	lea	(%rcx,%rdi,8), %rsi
	vpxor	%xmm0, %xmm0, %xmm0
.Lzero_s_sc:
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$1, %rdi
	cmpq	%r12, %rdi
	jl	.Lzero_s_sc
.Lzero_s_done:
	vzeroupper

	# ---- Zero q[0..n-1] ----
	xorl	%eax, %eax
	testq	%r14, %r14
	jle	.Lzero_q_done
.Lzero_q:
	vmovsd	.Lzero(%rip), %xmm0
	movq	%r14, %rdx
	subq	%rax, %rdx
	cmpq	$4, %rdx
	jl	.Lzero_q_tail
	vpxor	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_q
.Lzero_q_tail:
	cmpq	$0, %rdx
	je	.Lzero_q_done
	movq	%rax, %rdi
	lea	(%r8,%rdi,8), %rsi
	vpxor	%xmm0, %xmm0, %xmm0
.Lzero_q_sc:
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$1, %rdi
	cmpq	%r14, %rdi
	jl	.Lzero_q_sc
.Lzero_q_done:
	vzeroupper

	# ---- Main loop over rows (i = 0 .. n-1) ----
	testq	%r14, %r14
	jle	.Lexit

	xorq	%r13, %r13            # r13 = i

.Lrow_loop:
	# rowBase = A + i*m*8
	movq	%r13, %rsi
	imulq	%r12, %rsi            # rsi = i*m
	lea	(%rbx,%rsi,8), %rsi   # rsi = &A[i*m]

	# rdi = &q[i]
	movq	%r8, %rdi
	lea	(%rdi,%r13,8), %rdi

	# Load r[i] into xmm15
	vmovsd	(%r15,%r13,8), %xmm15  # xmm15 = r[i]

	# qacc = 0
	vpxor	%xmm14, %xmm14, %xmm14

	# pointers: r10 -> A row, r11 -> p, rdx -> s
	movq	%rsi, %r10            # r10 = &A[i*m]
	movq	%r9,  %r11            # r11 = &p[0]
	movq	%rcx, %rdx            # rdx = &s[0]

	movq	%r12, %rax            # rax = m (loop counter)

	.p2align 4
.Linner:
	vmovsd	(%r10), %xmm0         # xmm0 = A[i*m+j]
	vmovsd	(%r11), %xmm1         # xmm1 = p[j]
	vmovsd	(%rdx), %xmm2         # xmm2 = s[j]

	# s[j] += r[i] * A
	vmulsd	%xmm15, %xmm0, %xmm3  # xmm3 = r[i] * A
	vaddsd	%xmm3, %xmm2, %xmm2   # xmm2 = s[j] + r[i]*A
	vmovsd	%xmm2, (%rdx)         # store s[j]

	# qacc += A * p[j]
	vmulsd	%xmm1, %xmm0, %xmm3   # xmm3 = A * p[j]
	vaddsd	%xmm3, %xmm14, %xmm14 # xmm14 += A*p[j]

	addq	$8, %r10
	addq	$8, %r11
	addq	$8, %rdx
	subq	$1, %rax
	jnz	.Linner

	vmovsd	%xmm14, (%rdi)        # store q[i]

	addq	$1, %r13
	cmpq	%r14, %r13
	jl	.Lrow_loop

.Lexit:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section	.rodata
	.p2align	3
.Lzero:
	.double	0.0
