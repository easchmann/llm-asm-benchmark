	.text
	.globl	atax
	.type	atax, @function
atax:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbp               # rbp = m
	mov	%rsi, %r11               # r11 = n
	mov	%rdx, %r12               # r12 = A
	mov	%rcx, %rdi               # rdi = x  (kept in rdi)
	mov	%r8, %r14                # r14 = y
	mov	%r9, %r15                # r15 = tmp

	cmp	$0, %rbp
	jle	.Ldone

	mov	%r11, %r13
	shl	$3, %r13                 # r13 = sizeof(row) = n*8

	# ============ Pass 1: tmp[i] = sum_j A[i][j]*x[j] ============
	xor	%r8d, %r8d               # i = 0
	mov	%r12, %r9                # r9 = &A[i][0]

.Lrow:
	vzeroupper
	vpxor	%xmm4, %xmm4, %xmm4    # vector accumulator
	vpxor	%xmm6, %xmm6, %xmm6    # scalar accumulator (for tail)

	mov	%r11, %rcx
	mov	%rcx, %rdx
	shr	$3, %rdx                # rdx = n/8  (process 8 at a time = 4 x ymm... actually 2 ymm)
	and	$7, %ecx                # ecx = n%8

	mov	%rdi, %rsi              # rsi = &x[j]
	mov	%r9, %rax               # rax = &A[i][j]

	test	%rdx, %rdx
	je	.Lr_tail

.Lr8:
	vmovupd	(%rax), %ymm0
	vmovupd	32(%rax), %ymm1
	vmulpd	(%rsi), %ymm0, %ymm0
	vmulpd	32(%rsi), %ymm1, %ymm1
	vaddpd	%ymm0, %ymm4, %ymm4
	vaddpd	%ymm1, %ymm4, %ymm4
	add	$64, %rax
	add	$64, %rsi
	dec	%rdx
	jnz	.Lr8

.Lr_tail:
	test	%ecx, %ecx
	je	.Lr_reduce

.Lr_s:
	vmovsd	(%rax), %xmm0
	vmulsd	(%rsi), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6
	add	$8, %rax
	add	$8, %rsi
	dec	%ecx
	jnz	.Lr_s

.Lr_reduce:
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4   # sum within xmm4: sum in both doubles
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%r8,8)    # tmp[i] = sum

	add	%r13, %r9
	inc	%r8
	cmp	%rbp, %r8
	jl	.Lrow

	# ============ Pass 2: y[j] = sum_i tmp[i]*A[i][j] ============
	xor	%r8d, %r8d               # j = 0

.Lcol:
	mov	%r15, %rsi               # rsi = &tmp[0]
	lea	(%r12,%r8,8), %rax      # rax = &A[0][j]
	vzeroupper
	vxorpd	%xmm6, %xmm6, %xmm6

	mov	%rbp, %rcx               # rcx = m

.Lc_loop:
	vmovsd	(%rsi), %xmm0          # tmp[i]
	vmulsd	(%rax), %xmm0, %xmm0   # A[i][j]
	vaddsd	%xmm0, %xmm6, %xmm6
	add	$8, %rsi
	add	%r13, %rax
	dec	%ecx
	jnz	.Lc_loop

	vmovsd	%xmm6, (%r14,%r8,8)    # y[j] = sum

	inc	%r8
	cmp	%r11, %r8
	jl	.Lcol

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	atax, .-atax
