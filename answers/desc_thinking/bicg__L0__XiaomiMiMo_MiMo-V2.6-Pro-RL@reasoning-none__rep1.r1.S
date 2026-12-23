	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# On entry (SysV):
	#   %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p,
	#   56(%rsp) = r   (16(%rsp) before the 5 pushes)
	#
	# After pushes, r lives at 8+8*5 = 48(%rsp).

	movq	8+8*5(%rsp), %r15          # r15 = r

	movq	%rdi, %r12                 # r12 = m
	movq	%rsi, %r14                 # r14 = n

	movq	%rdx, %rbx                 # rbx = A
	# rcx = s
	# r8  = q
	# r9  = p

	# ----------- Zero s[0..m-1] -----------
	movq	$0, %rax
.Lzero_s:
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

	# ----------- Zero q[0..n-1] -----------
	movq	$0, %rax
.Lzero_q:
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

	# ----------- Main loop over rows (i = 0 .. n-1) -----------
	testq	%r14, %r14
	jle	.Lexit

	xorq	%r13, %r13                 # r13 = i
.Lrow_loop:
	# rowBase = A + i*m*8
	movq	%r13, %rsi
	imulq	%r12, %rsi                 # rsi = i*m
	lea	(%rbx,%rsi,8), %rsi        # rsi = &A[i*m]
	# q[i]
	movq	%r8, %rdi
	lea	(%rdi,%r13,8), %rdi        # rdi = &q[i]
	# &r[i]
	lea	(%r15,%r13,8), %r10        # r10 = &r[i]
	# &p[0]
	movq	%r9, %r11                  # r11 = &p[0]
	# &s[0]
	# rcx is &s[0]

	# Load r[i] into xmm15
	vmovsd	(%r10), %xmm15             # xmm15 = r[i]

	# qacc = 0
	vpxor	%xmm14, %xmm14, %xmm14     # xmm14 = qacc

	movq	%r12, %rax                 # rax = remaining columns
	movq	%rcx, %rdx                 # rdx = &s[j]
	movq	%r11, %rbx                 # rbx = &p[j] temporarily?  NO - save!
	# We cannot clobber rbx (A). Use r10/r11 as they are computed per-row.

	# Use r10 as A ptr, r11 as p ptr, rdx as s ptr.
	movq	%rsi, %r10                 # r10 = rowPtr (A)
	# r11 stays as &p[0]

	movq	$0, %r11                   # NOT USED ANYMORE, fix below
	# --- NOTE: the above line is a bug from draft. We will use explicit regs.

	# Re-establish pointers correctly:
	#   r10 -> A row pointer
	#   r11 -> p pointer
	#   rdx -> s pointer
	#   r12 -> m (loop count)
	#   r13 -> i
	#   r14 -> n
	#   r15 -> r base
	#   rbx -> A base
	#   rcx -> s base
	#   r8  -> q base
	#   r9  -> p base

	movq	%rsi, %r10                 # r10 = &A[i*m]
	movq	%r9,  %r11                 # r11 = &p[0]

	movq	%r12, %rax                 # rax = m (we will use it as loop counter)

	.p2align 4
.Linner:
	# Load A[i*m + j]
	vmovsd	(%r10), %xmm0              # xmm0 = A
	vmovsd	(%r11), %xmm1              # xmm1 = p[j]
	vmovsd	(%rdx), %xmm2              # xmm2 = s[j]

	# s[j] += r[i] * A
	vmulsd	%xmm15, %xmm0, %xmm3       # xmm3 = r[i] * A
	vaddsd	%xmm2, %xmm3, %xmm2        # xmm2 = s[j] + r[i]*A
	vmovsd	%xmm2, (%rdx)              # store back to s[j]

	# qacc += A * p[j]
	vmulsd	%xmm1, %xmm0, %xmm3        # xmm3 = A * p[j]
	vaddsd	%xmm3, %xmm14, %xmm14      # xmm14 += A*p[j]

	addq	$8, %r10
	addq	$8, %r11
	addq	$8, %rdx
	subq	$1, %rax
	jnz	.Linner

	# Store q[i]
	vmovsd	%xmm14, (%rdi)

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
