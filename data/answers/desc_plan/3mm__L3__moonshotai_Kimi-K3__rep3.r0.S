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
	mov	%rdi, %rbx		# rbx = ni
	mov	%rsi, %r12		# r12 = nj
	mov	%r9,  %r13		# r13 = E
	mov	72(%rsp), %r14		# r14 = F
	mov	96(%rsp), %r15		# r15 = G
	mov	56(%rsp), %r10		# r10 = A (phase 1 left)
	mov	64(%rsp), %r11		# r11 = B (phase 1 right)
	# rdx = nk, rcx = nl, r8 = nm already in place

# ==================== Phase 1: E = A * B ====================
# rows = rbx (ni), inner = rdx (nk), cols = r12 (nj)
	xor	%eax, %eax		# i = 0
.Lp1_i:
	cmp	%rbx, %rax
	jge	.Lp1_done
	xor	%esi, %esi		# j = 0
.Lp1_c4:
	lea	4(%rsi), %rdi
	cmp	%r12, %rdi
	jg	.Lp1_c2
	# --- 4-wide block ---
	mov	%rax, %rbp
	imul	%rdx, %rbp		# i*nk
	lea	(%r10,%rbp,8), %rbp	# &A[i][0]
	lea	(%r11,%rsi,8), %r9	# &B[0][j]
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%edi, %edi		# k = 0
.Lp1_k4:
	vbroadcastsd (%rbp), %ymm1
	vmovupd	(%r9), %ymm2
	vfmadd231pd %ymm2, %ymm1, %ymm0
	add	$8, %rbp
	lea	(%r9,%r12,8), %r9	# next row of B (stride nj)
	add	$1, %rdi
	cmp	%rdx, %rdi
	jl	.Lp1_k4
	mov	%rax, %rdi
	imul	%r12, %rdi		# i*nj
	add	%rsi, %rdi		# i*nj + j
	vmovupd	%ymm0, (%r13,%rdi,8)
	add	$4, %rsi
	jmp	.Lp1_c4
.Lp1_c2:
	lea	2(%rsi), %rdi
	cmp	%r12, %rdi
	jg	.Lp1_c1
	# --- 2-wide block ---
	mov	%rax, %rbp
	imul	%rdx, %rbp
	lea	(%r10,%rbp,8), %rbp
	lea	(%r11,%rsi,8), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%edi, %edi
.Lp1_k2:
	vbroadcastsd (%rbp), %xmm1
	vmovupd	(%r9), %xmm2
	vfmadd231pd %xmm2, %xmm1, %xmm0
	add	$8, %rbp
	lea	(%r9,%r12,8), %r9
	add	$1, %rdi
	cmp	%rdx, %rdi
	jl	.Lp1_k2
	mov	%rax, %rdi
	imul	%r12, %rdi
	add	%rsi, %rdi
	vmovupd	%xmm0, (%r13,%rdi,8)
	add	$2, %rsi
.Lp1_c1:
	cmp	%r12, %rsi
	jge	.Lp1_row
	# --- scalar block ---
	mov	%rax, %rbp
	imul	%rdx, %rbp
	lea	(%r10,%rbp,8), %rbp
	lea	(%r11,%rsi,8), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%edi, %edi
.Lp1_k1:
	vmovsd	(%rbp), %xmm1
	vmovsd	(%r9), %xmm2
	vfmadd231sd %xmm2, %xmm1, %xmm0
	add	$8, %rbp
	lea	(%r9,%r12,8), %r9
	add	$1, %rdi
	cmp	%rdx, %rdi
	jl	.Lp1_k1
	mov	%rax, %rdi
	imul	%r12, %rdi
	add	%rsi, %rdi
	vmovsd	%xmm0, (%r13,%rdi,8)
.Lp1_row:
	add	$1, %rax
	jmp	.Lp1_i
.Lp1_done:

# ==================== Phase 2: F = C * D ====================
# rows = r12 (nj), inner = r8 (nm), cols = rcx (nl)
	mov	80(%rsp), %r10		# r10 = C
	mov	88(%rsp), %r11		# r11 = D
	xor	%eax, %eax		# i = 0
.Lp2_i:
	cmp	%r12, %rax
	jge	.Lp2_done
	xor	%esi, %esi		# j = 0
.Lp2_c4:
	lea	4(%rsi), %rdi
	cmp	%rcx, %rdi
	jg	.Lp2_c2
	# --- 4-wide block ---
	mov	%rax, %rbp
	imul	%r8, %rbp		# i*nm
	lea	(%r10,%rbp,8), %rbp	# &C[i][0]
	lea	(%r11,%rsi,8), %r9	# &D[0][j]
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%edi, %edi
.Lp2_k4:
	vbroadcastsd (%rbp), %ymm1
	vmovupd	(%r9), %ymm2
	vfmadd231pd %ymm2, %ymm1, %ymm0
	add	$8, %rbp
	lea	(%r9,%rcx,8), %r9	# next row of D (stride nl)
	add	$1, %rdi
	cmp	%r8, %rdi
	jl	.Lp2_k4
	mov	%rax, %rdi
	imul	%rcx, %rdi		# i*nl
	add	%rsi, %rdi		# i*nl + j
	vmovupd	%ymm0, (%r14,%rdi,8)
	add	$4, %rsi
	jmp	.Lp2_c4
.Lp2_c2:
	lea	2(%rsi), %rdi
	cmp	%rcx, %rdi
	jg	.Lp2_c1
	# --- 2-wide block ---
	mov	%rax, %rbp
	imul	%r8, %rbp
	lea	(%r10,%rbp,8), %rbp
	lea	(%r11,%rsi,8), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%edi, %edi
.Lp2_k2:
	vbroadcastsd (%rbp), %xmm1
	vmovupd	(%r9), %xmm2
	vfmadd231pd %xmm2, %xmm1, %xmm0
	add	$8, %rbp
	lea	(%r9,%rcx,8), %r9
	add	$1, %rdi
	cmp	%r8, %rdi
	jl	.Lp2_k2
	mov	%rax, %rdi
	imul	%rcx, %rdi
	add	%rsi, %rdi
	vmovupd	%xmm0, (%r14,%rdi,8)
	add	$2, %rsi
.Lp2_c1:
	cmp	%rcx, %rsi
	jge	.Lp2_row
	# --- scalar block ---
	mov	%rax, %rbp
	imul	%r8, %rbp
	lea	(%r10,%rbp,8), %rbp
	lea	(%r11,%rsi,8), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%edi, %edi
.Lp2_k1:
	vmovsd	(%rbp), %xmm1
	vmovsd	(%r9), %xmm2
	vfmadd231sd %xmm2, %xmm1, %xmm0
	add	$8, %rbp
	lea	(%r9,%rcx,8), %r9
	add	$1, %rdi
	cmp	%r8, %rdi
	jl	.Lp2_k1
	mov	%rax, %rdi
	imul	%rcx, %rdi
	add	%rsi, %rdi
	vmovsd	%xmm0, (%r14,%rdi,8)
.Lp2_row:
	add	$1, %rax
	jmp	.Lp2_i
.Lp2_done:

# ==================== Phase 3: G = E * F ====================
# rows = rbx (ni), inner = r12 (nj), cols = rcx (nl)
	mov	%r13, %r10		# r10 = E
	mov	%r14, %r11		# r11 = F
	xor	%eax, %eax		# i = 0
.Lp3_i:
	cmp	%rbx, %rax
	jge	.Lp3_done
	xor	%esi, %esi		# j = 0
.Lp3_c4:
	lea	4(%rsi), %rdi
	cmp	%rcx, %rdi
	jg	.Lp3_c2
	# --- 4-wide block ---
	mov	%rax, %rbp
	imul	%r12, %rbp		# i*nj
	lea	(%r10,%rbp,8), %rbp	# &E[i][0]
	lea	(%r11,%rsi,8), %r9	# &F[0][j]
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%edi, %edi
.Lp3_k4:
	vbroadcastsd (%rbp), %ymm1
	vmovupd	(%r9), %ymm2
	vfmadd231pd %ymm2, %ymm1, %ymm0
	add	$8, %rbp
	lea	(%r9,%rcx,8), %r9	# next row of F (stride nl)
	add	$1, %rdi
	cmp	%r12, %rdi
	jl	.Lp3_k4
	mov	%rax, %rdi
	imul	%rcx, %rdi		# i*nl
	add	%rsi, %rdi		# i*nl + j
	vmovupd	%ymm0, (%r15,%rdi,8)
	add	$4, %rsi
	jmp	.Lp3_c4
.Lp3_c2:
	lea	2(%rsi), %rdi
	cmp	%rcx, %rdi
	jg	.Lp3_c1
	# --- 2-wide block ---
	mov	%rax, %rbp
	imul	%r12, %rbp
	lea	(%r10,%rbp,8), %rbp
	lea	(%r11,%rsi,8), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%edi, %edi
.Lp3_k2:
	vbroadcastsd (%rbp), %xmm1
	vmovupd	(%r9), %xmm2
	vfmadd231pd %xmm2, %xmm1, %xmm0
	add	$8, %rbp
	lea	(%r9,%rcx,8), %r9
	add	$1, %rdi
	cmp	%r12, %rdi
	jl	.Lp3_k2
	mov	%rax, %rdi
	imul	%rcx, %rdi
	add	%rsi, %rdi
	vmovupd	%xmm0, (%r15,%rdi,8)
	add	$2, %rsi
.Lp3_c1:
	cmp	%rcx, %rsi
	jge	.Lp3_row
	# --- scalar block ---
	mov	%rax, %rbp
	imul	%r12, %rbp
	lea	(%r10,%rbp,8), %rbp
	lea	(%r11,%rsi,8), %r9
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%edi, %edi
.Lp3_k1:
	vmovsd	(%rbp), %xmm1
	vmovsd	(%r9), %xmm2
	vfmadd231sd %xmm2, %xmm1, %xmm0
	add	$8, %rbp
	lea	(%r9,%rcx,8), %r9
	add	$1, %rdi
	cmp	%r12, %rdi
	jl	.Lp3_k1
	mov	%rax, %rdi
	imul	%rcx, %rdi
	add	%rsi, %rdi
	vmovsd	%xmm0, (%r15,%rdi,8)
.Lp3_row:
	add	$1, %rax
	jmp	.Lp3_i
.Lp3_done:

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
