# mm2 — D = beta*D + (alpha*(A*B)) * C
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#           stack args: 16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
#
# Strategy:
#   Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
#            (per row: zero tmp row, then rank-1 updates over k,
#             A element folded with alpha and broadcast)
#   Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
#            (per row: scale D row by beta, then rank-1 updates over j)
#
# Inner loops are vectorized with AVX (4 doubles/iter), scalar remainder.

	.text
	.globl mm2
	.type  mm2, @function

# ---- macro: zero a double array -------------------------------------------
# in:  %rdi = dest, %r8 = count, %ymm2 = zero
# out: array[0..count-1] = 0 ; clobbers %rdi, %r8, %xmm2 low lane unused
	.macro ZERO
.Lzvec\@:
	cmp  $4, %r8
	jb   .Lzsca\@
	vmovupd %ymm2, (%rdi)
	add  $32, %rdi
	sub  $4, %r8
	jmp  .Lzvec\@
.Lzsca\@:
	test %r8, %r8
	jz   .Lzdone\@
	movsd %xmm2, (%rdi)
	add  $8, %rdi
	dec  %r8
	jmp  .Lzsca\@
.Lzdone\@:
	.endm

# ---- macro: y[i] += a * x[i] ----------------------------------------------
# in:  %rdi = y, %rcx = x, %r8 = count, %ymm0 = a broadcast to all lanes
# out: updated y ; clobbers %rdi, %rcx, %r8, %xmm1/%ymm1
	.macro SAXPY
.Lsvec\@:
	cmp  $4, %r8
	jb   .Lssca\@
	vmovupd (%rcx), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vaddpd  (%rdi), %ymm1, %ymm1
	vmovupd %ymm1, (%rdi)
	add  $32, %rcx
	add  $32, %rdi
	sub  $4, %r8
	jmp  .Lsvec\@
.Lssca\@:
	test %r8, %r8
	jz   .Lsdone\@
	movsd (%rcx), %xmm1
	mulsd %xmm0, %xmm1
	addsd (%rdi), %xmm1
	movsd %xmm1, (%rdi)
	add  $8, %rcx
	add  $8, %rdi
	dec  %r8
	jmp  .Lssca\@
.Lsdone\@:
	.endm

# ---- macro: y[i] *= s ------------------------------------------------------
# in:  %rdi = y, %r8 = count, %ymm0 = s broadcast to all lanes
# out: updated y ; clobbers %rdi, %r8, %xmm1/%ymm1
	.macro SCALE
.Lcvec\@:
	cmp  $4, %r8
	jb   .Lcsca\@
	vmovupd (%rdi), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%rdi)
	add  $32, %rdi
	sub  $4, %r8
	jmp  .Lcvec\@
.Lcsca\@:
	test %r8, %r8
	jz   .Lcdone\@
	movsd (%rdi), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, (%rdi)
	add  $8, %rdi
	dec  %r8
	jmp  .Lcsca\@
.Lcdone\@:
	.endm

mm2:
	push %rbp
	mov  %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub  $104, %rsp

	# ---- save arguments ----
	mov  %rdi, 48(%rsp)          # ni
	movsd %xmm0, (%rsp)          # alpha
	movsd %xmm1, 8(%rsp)         # beta
	mov  %r8, 40(%rsp)           # tmp base

	mov  %rsi, %r15              # nj
	mov  %rdx, %r14              # nk
	mov  %rcx, %r13              # nl
	mov  %rdi, %r10              # i = ni
	mov  %r9, %rbx               # A row pointer
	mov  %r8, %r12               # tmp row pointer

############################################################################
# Phase 1: tmp = alpha * (A * B)
############################################################################
.Lp1i:
	# tmp row := 0
	mov  %r12, %rdi
	mov  %r15, %r8
	vxorpd %xmm2, %xmm2, %xmm2   # zeroes all of %ymm2
	ZERO

	xor  %esi, %esi              # k = 0
.Lp1k:
	movsd (%rbx,%rsi,8), %xmm0   # A[i][k]
	mulsd 0(%rsp), %xmm0         # *= alpha
	vbroadcastsd %xmm0, %ymm0    # a = alpha*A[i][k] in every lane
	mov  16(%rbp), %rcx          # B base
	mov  %rsi, %rax
	imul %r15, %rax              # k * nj
	lea  (%rcx,%rax,8), %rcx     # &B[k][0]
	mov  %r12, %rdi              # &tmp[i][0]
	mov  %r15, %r8               # nj
	SAXPY                        # tmp[i][:] += a * B[k][:]
	inc  %rsi
	cmp  %r14, %rsi
	jb   .Lp1k

	lea  (%rbx,%r14,8), %rbx     # next row of A
	lea  (%r12,%r15,8), %r12     # next row of tmp
	dec  %r10
	jnz  .Lp1i

############################################################################
# Phase 2: D = beta * D + tmp * C
############################################################################
	mov  48(%rsp), %r10          # i = ni
	mov  40(%rsp), %rbx          # tmp row pointer
	mov  32(%rbp), %r12          # D row pointer
.Lp2i:
	# D row *= beta
	vbroadcastsd 8(%rsp), %ymm0  # beta in every lane
	mov  %r12, %rdi
	mov  %r13, %r8               # nl
	SCALE

	xor  %esi, %esi              # j = 0
.Lp2j:
	movsd (%rbx,%rsi,8), %xmm0   # tmp[i][j]
	vbroadcastsd %xmm0, %ymm0    # t in every lane
	mov  24(%rbp), %rcx          # C base
	mov  %rsi, %rax
	imul %r13, %rax              # j * nl
	lea  (%rcx,%rax,8), %rcx     # &C[j][0]
	mov  %r12, %rdi              # &D[i][0]
	mov  %r13, %r8               # nl
	SAXPY                        # D[i][:] += t * C[j][:]
	inc  %rsi
	cmp  %r15, %rsi
	jb   .Lp2j

	lea  (%rbx,%r15,8), %rbx     # next row of tmp
	lea  (%r12,%r13,8), %r12     # next row of D
	dec  %r10
	jnz  .Lp2i

	vzeroupper
	add  $104, %rsp
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbx
	pop  %rbp
	ret

	.size mm2, .-mm2
