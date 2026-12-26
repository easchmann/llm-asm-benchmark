# mm2: D = alpha*A*B*C + beta*D
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512)
# tmp (ni x nj) receives alpha*A*B as the intermediate product.

	.text
	.globl mm2
	.type mm2, @function
mm2:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	# Stack args: B, C, D were pushed by the caller (after the 6 register args)
	mov	56(%rsp), %r10		# B
	mov	64(%rsp), %r11		# C
	mov	72(%rsp), %r12		# D

# ================= Phase 1: tmp = alpha * A * B =================
	# rbx = i, r13 = &tmp[i][0], r14 = &A[i][0], rbp = k, r15 = &B[k][0]
	# rax = j, r9 = nj & -4 ; xmm6 holds scalar s = alpha*A[i][k]
	mov	%r8,  %r13		# tmp row pointer
	mov	%r9,  %r14		# A row pointer
	mov	%rsi, %r9
	and	$-4,  %r9		# nj & -4 (vector loop bound)
	xor	%ebx, %ebx		# i = 0
.Lp1_row:
	# zero row i of tmp (contents undefined)
	vxorpd	%ymm4, %ymm4, %ymm4
	xor	%eax, %eax
.Lp1_zv:
	cmp	%r9,  %rax
	jae	.Lp1_zve
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4,   %rax
	jmp	.Lp1_zv
.Lp1_zve:
.Lp1_zs:
	cmp	%rsi, %rax
	jae	.Lp1_zse
	vmovsd	%xmm4, (%r13,%rax,8)
	inc	%rax
	jmp	.Lp1_zs
.Lp1_zse:
	xor	%ebp, %ebp		# k = 0
	mov	%r10, %r15		# B row pointer
.Lp1_k:
	cmp	%rdx, %rbp
	jae	.Lp1_ke
	# s = alpha * A[i][k]
	vmovsd	(%r14,%rbp,8), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vbroadcastsd %xmm6, %ymm2
	# tmp[i][j] += s * B[k][j], j in blocks of 4
	xor	%eax, %eax
.Lp1_v:
	cmp	%r9,  %rax
	jae	.Lp1_ve
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4,   %rax
	jmp	.Lp1_v
.Lp1_ve:
.Lp1_s:
	cmp	%rsi, %rax
	jae	.Lp1_se
	vmulsd	(%r15,%rax,8), %xmm6, %xmm6
	vmovsd	(%r13,%rax,8), %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	inc	%rax
	jmp	.Lp1_s
.Lp1_se:
	inc	%rbp
	lea	(%r15,%rsi,8), %r15	# next row of B
	jmp	.Lp1_k
.Lp1_ke:
	inc	%rbx
	lea	(%r13,%rsi,8), %r13	# next row of tmp
	lea	(%r14,%rdx,8), %r14	# next row of A
	cmp	%rdi, %rbx
	jb	.Lp1_row

# ================= Phase 2: D = beta*D + tmp*C =================
	# rbx = i, r13 = &tmp[i][0], r14 = &D[i][0], rbp = j, r15 = &C[j][0]
	# rax = l, r9 = nl & -4 ; xmm6 holds scalar t = tmp[i][j]
	vbroadcastsd %xmm1, %ymm3	# beta broadcast
	mov	%r8,  %r13		# tmp row pointer
	mov	%r12, %r14		# D row pointer
	mov	%rcx, %r9
	and	$-4,  %r9		# nl & -4 (vector loop bound)
	xor	%ebx, %ebx		# i = 0
.Lp2_row:
	# D[i][l] *= beta, l in blocks of 4
	xor	%eax, %eax
.Lp2_bv:
	cmp	%r9,  %rax
	jae	.Lp2_bve
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4,   %rax
	jmp	.Lp2_bv
.Lp2_bve:
.Lp2_bs:
	cmp	%rcx, %rax
	jae	.Lp2_bse
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lp2_bs
.Lp2_bse:
	xor	%ebp, %ebp		# j = 0
	mov	%r11, %r15		# C row pointer
.Lp2_j:
	cmp	%rsi, %rbp
	jae	.Lp2_je
	# t = tmp[i][j]
	vmovsd	(%r13,%rbp,8), %xmm6
	vbroadcastsd %xmm6, %ymm2
	# D[i][l] += t * C[j][l], l in blocks of 4
	xor	%eax, %eax
.Lp2_v:
	cmp	%r9,  %rax
	jae	.Lp2_ve
	vmovupd	(%r14,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4,   %rax
	jmp	.Lp2_v
.Lp2_ve:
.Lp2_s:
	cmp	%rcx, %rax
	jae	.Lp2_se
	vmulsd	(%r15,%rax,8), %xmm6, %xmm6
	vmovsd	(%r14,%rax,8), %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	inc	%rax
	jmp	.Lp2_s
.Lp2_se:
	inc	%rbp
	lea	(%r15,%rcx,8), %r15	# next row of C
	jmp	.Lp2_j
.Lp2_je:
	inc	%rbx
	lea	(%r14,%rcx,8), %r14	# next row of D
	lea	(%r13,%rsi,8), %r13	# next row of tmp
	cmp	%rdi, %rbx
	jb	.Lp2_row

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	vzeroupper
	ret
	.size mm2, .-mm2
