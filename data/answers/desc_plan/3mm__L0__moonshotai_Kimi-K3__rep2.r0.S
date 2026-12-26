# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV args:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack at entry: [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
# After 6 pushes + sub $24: locals at [rsp+0], args at 80/88/96/104/112/120.

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp

	mov	%rsi, %r12
	shl	$3, %r12		# r12 = nj*8
	mov	%rcx, %r13
	shl	$3, %r13		# r13 = nl*8

# ================= Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) ==========
# R = ni (rdi), K = nk (rdx), L = nj (rsi), strides = r12
	mov	%rsi, %rax
	and	$-4, %rax
	mov	%rax, (%rsp)		# nvec = nj & -4

	mov	%r9, %rbx		# dest row ptr = E
	mov	80(%rsp), %r10		# left walking ptr = A
	mov	88(%rsp), %r11		# right base = B

	xor	%r14d, %r14d		# i = 0
.Lp1_i:
	cmp	%rdi, %r14
	jge	.Lp1_i_done
	mov	%r11, %rbp		# right row ptr = B

	# peeled k = 0: E[i,j] = A[i,0] * B[0,j]   (pure store)
	vbroadcastsd (%r10), %ymm0
	xor	%eax, %eax
.Lp1_p0v:
	cmp	(%rsp), %rax
	jge	.Lp1_p0s
	vmovupd	(%rbp,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	add	$4, %rax
	jmp	.Lp1_p0v
.Lp1_p0s:
	cmp	%rsi, %rax
	jge	.Lp1_p0d
	vmovsd	(%rbp,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	add	$1, %rax
	jmp	.Lp1_p0s
.Lp1_p0d:
	add	$8, %r10
	add	%r12, %rbp

	# k = 1 .. nk-1: E[i,j] += A[i,k] * B[k,j]
	mov	$1, %r15
.Lp1_k:
	cmp	%rdx, %r15
	jge	.Lp1_kd
	vbroadcastsd (%r10), %ymm0
	xor	%eax, %eax
.Lp1_kv:
	cmp	(%rsp), %rax
	jge	.Lp1_ks
	vmovupd	(%rbp,%rax,8), %ymm1
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	add	$4, %rax
	jmp	.Lp1_kv
.Lp1_ks:
	cmp	%rsi, %rax
	jge	.Lp1_kn
	vmovsd	(%rbp,%rax,8), %xmm1
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	add	$1, %rax
	jmp	.Lp1_ks
.Lp1_kn:
	add	$8, %r10
	add	%r12, %rbp
	add	$1, %r15
	jmp	.Lp1_k
.Lp1_kd:
	add	%r12, %rbx
	add	$1, %r14
	jmp	.Lp1_i
.Lp1_i_done:

# ================= Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) ==========
# R = nj (rsi), K = nm (r8), L = nl (rcx), strides = r13
	mov	%rcx, %rax
	and	$-4, %rax
	mov	%rax, (%rsp)		# nvec = nl & -4

	mov	96(%rsp), %rbx		# dest row ptr = F
	mov	104(%rsp), %r10		# left walking ptr = C
	mov	112(%rsp), %r11		# right base = D

	xor	%r14d, %r14d		# i = 0
.Lp2_i:
	cmp	%rsi, %r14
	jge	.Lp2_i_done
	mov	%r11, %rbp		# right row ptr = D

	# peeled k = 0: F[i,j] = C[i,0] * D[0,j]
	vbroadcastsd (%r10), %ymm0
	xor	%eax, %eax
.Lp2_p0v:
	cmp	(%rsp), %rax
	jge	.Lp2_p0s
	vmovupd	(%rbp,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	add	$4, %rax
	jmp	.Lp2_p0v
.Lp2_p0s:
	cmp	%rcx, %rax
	jge	.Lp2_p0d
	vmovsd	(%rbp,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	add	$1, %rax
	jmp	.Lp2_p0s
.Lp2_p0d:
	add	$8, %r10
	add	%r13, %rbp

	# k = 1 .. nm-1: F[i,j] += C[i,k] * D[k,j]
	mov	$1, %r15
.Lp2_k:
	cmp	%r8, %r15
	jge	.Lp2_kd
	vbroadcastsd (%r10), %ymm0
	xor	%eax, %eax
.Lp2_kv:
	cmp	(%rsp), %rax
	jge	.Lp2_ks
	vmovupd	(%rbp,%rax,8), %ymm1
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	add	$4, %rax
	jmp	.Lp2_kv
.Lp2_ks:
	cmp	%rcx, %rax
	jge	.Lp2_kn
	vmovsd	(%rbp,%rax,8), %xmm1
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	add	$1, %rax
	jmp	.Lp2_ks
.Lp2_kn:
	add	$8, %r10
	add	%r13, %rbp
	add	$1, %r15
	jmp	.Lp2_k
.Lp2_kd:
	add	%r13, %rbx
	add	$1, %r14
	jmp	.Lp2_i
.Lp2_i_done:

# ================= Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) ==========
# R = ni (rdi), K = nj (rsi), L = nl (rcx), strides = r13
	mov	%rcx, %rax
	and	$-4, %rax
	mov	%rax, (%rsp)		# nvec = nl & -4

	mov	120(%rsp), %rbx		# dest row ptr = G
	mov	%r9, %r10		# left walking ptr = E
	mov	96(%rsp), %r11		# right base = F

	xor	%r14d, %r14d		# i = 0
.Lp3_i:
	cmp	%rdi, %r14
	jge	.Lp3_i_done
	mov	%r11, %rbp		# right row ptr = F

	# peeled k = 0: G[i,j] = E[i,0] * F[0,j]
	vbroadcastsd (%r10), %ymm0
	xor	%eax, %eax
.Lp3_p0v:
	cmp	(%rsp), %rax
	jge	.Lp3_p0s
	vmovupd	(%rbp,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	add	$4, %rax
	jmp	.Lp3_p0v
.Lp3_p0s:
	cmp	%rcx, %rax
	jge	.Lp3_p0d
	vmovsd	(%rbp,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	add	$1, %rax
	jmp	.Lp3_p0s
.Lp3_p0d:
	add	$8, %r10
	add	%r13, %rbp

	# k = 1 .. nj-1: G[i,j] += E[i,k] * F[k,j]
	mov	$1, %r15
.Lp3_k:
	cmp	%rsi, %r15
	jge	.Lp3_kd
	vbroadcastsd (%r10), %ymm0
	xor	%eax, %eax
.Lp3_kv:
	cmp	(%rsp), %rax
	jge	.Lp3_ks
	vmovupd	(%rbp,%rax,8), %ymm1
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	add	$4, %rax
	jmp	.Lp3_kv
.Lp3_ks:
	cmp	%rcx, %rax
	jge	.Lp3_kn
	vmovsd	(%rbp,%rax,8), %xmm1
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	add	$1, %rax
	jmp	.Lp3_ks
.Lp3_kn:
	add	$8, %r10
	add	%r13, %rbp
	add	$1, %r15
	jmp	.Lp3_k
.Lp3_kd:
	add	%r13, %rbx
	add	$1, %r14
	jmp	.Lp3_i
.Lp3_i_done:

	vzeroupper
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
