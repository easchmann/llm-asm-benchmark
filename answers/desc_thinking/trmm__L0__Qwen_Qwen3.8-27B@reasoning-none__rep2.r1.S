	.text
	.globl trmm
	.type trmm, @function
	.align 16

trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# rdi=m, rsi=n, rdx=&alpha, rcx=A, r8=B

	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r9
	push   %r10
	push   %r11
	push   %r8
	# 10 pushes, rsp aligned to 16

	mov    %rdi, %r14      # r14 = m
	mov    %rsi, %r15      # r15 = n
	mov    %rcx, %r13      # r13 = A
	mov    %r8,  %r12      # r12 = B
	movsd  (%rdx), %xmm6   # xmm6 = alpha

	cmp    $0, %r14
	jle    .Ldone

	xor    %r9, %r9         # r9 = i

.Li_loop:
	cmp    %r14, %r9
	jge    .Ldone

	# r9 = i
	# B_i = B + i*n*8
	mov    %r9, %rax
	imul   %r15, %rax
	lea    (%r12, %rax, 8), %r11   # r11 = B_i

	# A base for col i: A + i*8
	mov    %r9, %rax
	lea    (%r13, %rax, 8), %rax   # rax = A + i*8

	# k = i+1
	mov    %r9, %r10
	inc    %r10

	cmp    %r14, %r10
	jge    .Lskip_k

.Lk_loop:
	# r10 = k
	# A[k*m+i] at (A + i*8) + k*m*8
	mov    %r10, %rcx
	imul   %r14, %rcx
	mov    %r9, %rax
	lea    (%r13, %rax, 8), %rax
	lea    (%rax, %rcx, 8), %rcx
	movsd  (%rcx), %xmm7

	# B_k = B + k*n*8
	mov    %r10, %rcx
	imul   %r15, %rcx
	lea    (%r12, %rcx, 8), %rcx

	# rsi = B_i, rdi = B_k
	mov    %r11, %rsi
	mov    %rcx, %rdi

	# j = 0
	xor    %rax, %rax

	# Vector loop: 4 doubles at a time
	mov    %r15, %rbx
	shr    $2, %rbx
	mov    %rbx, %r8

.Lvec_loop:
	test   %r8, %r8
	jle    .Lvec_done

	# Broadcast xmm7 to ymm7 using VPBROADCASTSD
	# Actually, for 256-bit, we can use VPBROADCASTSD with ymm destination? No.
	# For 256-bit broadcast of a scalar double, we need to do it differently.
	# One way: vinserti128 to duplicate the 128-bit part
	vpbroadcastsd %xmm7, %xmm7    # broadcast within 128-bit
	vinserti128  $1, %xmm7, %xmm7, %ymm7  # duplicate to upper 128-bit

	vmovupd (%rdi, %rax, 8), %ymm0
	vmulpd  %ymm7, %ymm0, %ymm0
	vmovupd (%rsi, %rax, 8), %ymm1
	vaddpd  %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%rsi, %rax, 8)
	add    $4, %rax
	dec    %r8
	jmp    .Lvec_loop

.Lvec_done:
	# Remainder
	mov    %r15, %rbx
	and    $3, %rbx
	mov    %rbx, %r8

.Lrem_loop:
	test   %r8, %r8
	jle    .Lskip_rem
	movsd  (%rdi, %rax, 8), %xmm1
	vmulsd %xmm7, %xmm1, %xmm1
	movsd  (%rsi, %rax, 8), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	movsd  %xmm2, (%rsi, %rax, 8)
	add    $1, %rax
	dec    %r8
	jmp    .Lrem_loop

.Lskip_rem:
	inc    %r10
	cmp    %r14, %r10
	jl     .Lk_loop

.Lskip_k:
	# Multiply B_i by alpha
	mov    %r11, %rsi
	xor    %rax, %rax

	mov    %r15, %rbx
	shr    $2, %rbx
	mov    %rbx, %r8

	# Broadcast alpha to ymm6
	vpbroadcastsd %xmm6, %xmm6
	vinserti128  $1, %xmm6, %xmm6, %ymm6

.Lalpha_vec:
	test   %r8, %r8
	jle    .Lalpha_vec_done
	vmovupd (%rsi, %rax, 8), %ymm0
	vmulpd  %ymm6, %ymm0, %ymm0
	vmovupd %ymm0, (%rsi, %rax, 8)
	add    $4, %rax
	dec    %r8
	jmp    .Lalpha_vec

.Lalpha_vec_done:
	mov    %r15, %rbx
	and    $3, %rbx
	mov    %rbx, %r8

.Lalpha_rem:
	test   %r8, %r8
	jle    .Lnext_i
	movsd  (%rsi, %rax, 8), %xmm0
	vmulsd %xmm6, %xmm0, %xmm0
	movsd  %xmm0, (%rsi, %rax, 8)
	add    $1, %rax
	dec    %r8
	jmp    .Lalpha_rem

.Lnext_i:
	inc    %r9
	jmp    .Li_loop

.Ldone:
	pop    %r8
	pop    %r11
	pop    %r10
	pop    %r9
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	pop    %rbp
	ret
	.size trmm, .-trmm
