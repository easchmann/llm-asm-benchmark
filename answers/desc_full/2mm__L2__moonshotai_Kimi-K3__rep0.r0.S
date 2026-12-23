	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	# Load stack arguments before pushing anything
	# args: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
	# stack: 8(%rsp)=B 16(%rsp)=C 24(%rsp)=D
	mov	8(%rsp), %r10		# B
	mov	16(%rsp), %r11		# C
	mov	24(%rsp), %rax		# D

	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rax			# save D on stack

	mov	%rdi, %r12		# ni
	mov	%rsi, %r13		# nj
	mov	%rdx, %r14		# nk
	mov	%rcx, %r15		# nl
	mov	%r8, %rbx		# tmp base
	mov	%r9, %rbp		# A row pointer (advanced per i)

	vbroadcastsd	%xmm0, %ymm14	# alpha (all lanes)
	vbroadcastsd	%xmm1, %ymm15	# beta (all lanes)
	vxorpd	%ymm13, %ymm13, %ymm13	# zero

	# ---------------- phase 1: tmp = alpha * A * B ----------------
	xor	%edi, %edi		# i = 0
	mov	%rbx, %rax		# tmp row pointer
.Lp1_i:
	mov	%r13, %rdx		# rdx = nj & ~3 (vector bound)
	and	$-4, %rdx

	# zero tmp row
	xor	%ecx, %ecx
.Lp1_zv:
	cmp	%rdx, %rcx
	jae	.Lp1_zs
	vmovupd	%ymm13, (%rax,%rcx,8)
	add	$4, %rcx
	jmp	.Lp1_zv
.Lp1_zs:
	cmp	%r13, %rcx
	jae	.Lp1_zd
	vmovsd	%xmm13, (%rax,%rcx,8)
	inc	%rcx
	jmp	.Lp1_zs
.Lp1_zd:

	# k loop: tmp[i][:] += (alpha*A[i][k]) * B[k][:]
	xor	%r9d, %r9d		# k = 0
	mov	%r10, %rsi		# B row pointer
.Lp1_k:
	cmp	%r14, %r9
	jae	.Lp1_kd
	vmovsd	(%rbp,%r9,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0	# alpha * A[i][k]
	vbroadcastsd	%xmm0, %ymm1
	xor	%ecx, %ecx		# j = 0
.Lp1_jv:
	cmp	%rdx, %rcx
	jae	.Lp1_js
	vmovupd	(%rax,%rcx,8), %ymm2
	vfmadd231pd	(%rsi,%rcx,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rax,%rcx,8)
	add	$4, %rcx
	jmp	.Lp1_jv
.Lp1_js:
	cmp	%r13, %rcx
	jae	.Lp1_jd
	vmovsd	(%rax,%rcx,8), %xmm2
	vfmadd231sd	(%rsi,%rcx,8), %xmm1, %xmm2
	vmovsd	%xmm2, (%rax,%rcx,8)
	inc	%rcx
	jmp	.Lp1_js
.Lp1_jd:
	lea	(%rsi,%r13,8), %rsi	# next B row
	inc	%r9
	jmp	.Lp1_k
.Lp1_kd:
	lea	(%rax,%r13,8), %rax	# next tmp row
	lea	(%rbp,%r14,8), %rbp	# next A row
	inc	%rdi
	cmp	%r12, %rdi
	jb	.Lp1_i

	# ---------------- phase 2: D = beta*D + tmp * C ----------------
	mov	(%rsp), %r10		# D base
	mov	%r15, %r14		# r14 = nl & ~3 (vector bound), nk dead now
	and	$-4, %r14
	xor	%edi, %edi		# i = 0
	mov	%rbx, %rax		# tmp row pointer
	mov	%r10, %rbp		# D row pointer
.Lp2_i:
	# scale D row by beta
	xor	%ecx, %ecx		# l = 0
.Lp2_sv:
	cmp	%r14, %rcx
	jae	.Lp2_ss
	vmovupd	(%rbp,%rcx,8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbp,%rcx,8)
	add	$4, %rcx
	jmp	.Lp2_sv
.Lp2_ss:
	cmp	%r15, %rcx
	jae	.Lp2_sd
	vmovsd	(%rbp,%rcx,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbp,%rcx,8)
	inc	%rcx
	jmp	.Lp2_ss
.Lp2_sd:

	# j loop: D[i][:] += tmp[i][j] * C[j][:]
	xor	%r9d, %r9d		# j = 0
	mov	%r11, %rsi		# C row pointer
.Lp2_j:
	cmp	%r13, %r9
	jae	.Lp2_jd
	vbroadcastsd	(%rax,%r9,8), %ymm1	# tmp[i][j]
	xor	%ecx, %ecx		# l = 0
.Lp2_lv:
	cmp	%r14, %rcx
	jae	.Lp2_ls
	vmovupd	(%rbp,%rcx,8), %ymm2
	vfmadd231pd	(%rsi,%rcx,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rbp,%rcx,8)
	add	$4, %rcx
	jmp	.Lp2_lv
.Lp2_ls:
	cmp	%r15, %rcx
	jae	.Lp2_ld
	vmovsd	(%rbp,%rcx,8), %xmm2
	vfmadd231sd	(%rsi,%rcx,8), %xmm1, %xmm2
	vmovsd	%xmm2, (%rbp,%rcx,8)
	inc	%rcx
	jmp	.Lp2_ls
.Lp2_ld:
	lea	(%rsi,%r15,8), %rsi	# next C row
	inc	%r9
	jmp	.Lp2_j
.Lp2_jd:
	lea	(%rax,%r13,8), %rax	# next tmp row
	lea	(%rbp,%r15,8), %rbp	# next D row
	inc	%rdi
	cmp	%r12, %rdi
	jb	.Lp2_i

	vzeroupper
	pop	%rax			# discard saved D
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
