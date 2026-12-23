	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# For each row i (top to bottom), B[i,:] += A[k,i] * B[k,:] for k = i+1..m-1
# (the rows k > i are still unmodified at that point), then B[i,:] *= alpha.
# Terms are accumulated in ascending k order with separate multiply and add
# (no FMA), so the rounding order matches the naive reference loop.
#
# Register use:
#   r8  = m               r9  = n
#   r10 = i               r11 = k
#   r12 = n*8 (B row stride in bytes)
#   r13 = m*8 (A row stride in bytes)
#   r14 = &B[i,0]         rbx = &B[k,0]
#   rbp = &A[k,i]         rax = j        rdi = loop limit
#   ymm15 = alpha in all lanes (low lane is alpha for the xmm/scalar paths)

trmm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14

	mov	%rdi, %r8			# m
	mov	%rsi, %r9			# n
	mov	%rcx, %r14			# &B[0,0]

	mov	%r9, %r12
	shl	$3, %r12			# n*8
	mov	%r8, %r13
	shl	$3, %r13			# m*8

	vbroadcastsd	%xmm0, %ymm15		# alpha in all 4 lanes (low lane used by xmm/scalar code)

	xor	%r10d, %r10d			# i = 0

.Louter:
	cmp	%r8, %r10
	jge	.Ldone

	# k = i + 1
	lea	1(%r10), %r11
	# rbp = &A[(i+1)*m + i] = rdx + (i+1)*m*8 + i*8
	mov	%r11, %rbp
	imul	%r13, %rbp
	add	%rdx, %rbp
	lea	(%rbp,%r10,8), %rbp
	# rbx = &B[(i+1), 0]
	mov	%r14, %rbx
	add	%r12, %rbx

.Lk_loop:
	cmp	%r8, %r11
	jge	.Lk_done

	vbroadcastsd	(%rbp), %ymm1		# a = A[k,i] in all lanes
	vmovddup	(%rbp), %xmm2		# a in both lanes (xmm form)

	xor	%eax, %eax			# j = 0

	# 4-wide body: while j + 4 <= n
	lea	-3(%r9), %rdi
.Lj4:
	cmp	%rdi, %rax
	jge	.Lj2_setup
	vmovupd	(%rbx,%rax,8), %ymm3		# B[k, j..j+3]
	vmulpd	%ymm1, %ymm3, %ymm3		# a * B[k,j]
	vmovupd	(%r14,%rax,8), %ymm4		# B[i, j..j+3]
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4, %rax
	jmp	.Lj4

	# 2-wide body: while j + 2 <= n
.Lj2_setup:
	lea	-1(%r9), %rdi
.Lj2:
	cmp	%rdi, %rax
	jge	.Lj1
	vmovupd	(%rbx,%rax,8), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vmovupd	(%r14,%rax,8), %xmm4
	vaddpd	%xmm3, %xmm4, %xmm4
	vmovupd	%xmm4, (%r14,%rax,8)
	add	$2, %rax
	jmp	.Lj2

	# scalar tail
.Lj1:
	cmp	%r9, %rax
	jge	.Lk_next
	vmovsd	(%rbx,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r14,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lj1

.Lk_next:
	add	%r13, %rbp			# &A[k+1,i]
	add	%r12, %rbx			# &B[k+1,0]
	inc	%r11
	jmp	.Lk_loop

.Lk_done:
	# B[i,:] = alpha * B[i,:]
	xor	%eax, %eax
	lea	-3(%r9), %rdi
.Ls4:
	cmp	%rdi, %rax
	jge	.Ls2_setup
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4, %rax
	jmp	.Ls4

.Ls2_setup:
	lea	-1(%r9), %rdi
.Ls2:
	cmp	%rdi, %rax
	jge	.Ls1
	vmovupd	(%r14,%rax,8), %xmm4
	vmulpd	%xmm15, %xmm4, %xmm4
	vmovupd	%xmm4, (%r14,%rax,8)
	add	$2, %rax
	jmp	.Ls2

.Ls1:
	cmp	%r9, %rax
	jge	.Lrow_done
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Ls1

.Lrow_done:
	inc	%r10
	add	%r12, %r14			# next row of B
	jmp	.Louter

.Ldone:
	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
