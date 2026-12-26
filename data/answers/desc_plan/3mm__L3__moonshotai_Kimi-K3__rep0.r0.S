	.text
	.globl	mm3
	.type	mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Entry args (System V):
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
#
# Frame layout after prologue (rbp = rsp after push %rbp):
#   [rbp+16]=A  [rbp+24]=B  [rbp+32]=F  [rbp+40]=C  [rbp+48]=D  [rbp+56]=G
#   [rbp-48]=ni [rbp-56]=nj [rbp-64]=nk [rbp-72]=nl [rbp-80]=nm [rbp-88]=E
#
# Register roles inside each GEMM phase  O(MxC) = L(MxN) * R(NxC):
#   rbx = row index i          r12 = M          r14 = N
#   r15 = 8*N (L row stride)   rdx = 8*C (R and O row stride)
#   r10 = 8*C - 32 (vector-block threshold)
#   rax = R base   r8 = L row base   r9 = O row base
#   r11 = 8*j (column byte offset)   rcx = k counter
#   rsi = L-row cursor   rdi = R cursor
#   ymm0 = accumulator, ymm1 = broadcast L(i,k), ymm2 = R(k, j..j+3)

mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$56, %rsp		# locals; rsp stays 16-byte aligned

	# spill register arguments so all arg registers are reusable
	mov	%rdi, -48(%rbp)		# ni
	mov	%rsi, -56(%rbp)		# nj
	mov	%rdx, -64(%rbp)		# nk
	mov	%rcx, -72(%rbp)		# nl
	mov	%r8,  -80(%rbp)		# nm
	mov	%r9,  -88(%rbp)		# E

# ----------------------------------------------------------------------
# Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
#   M = ni, N = nk, C = nj, L = A, R = B, O = E
# ----------------------------------------------------------------------
	mov	-48(%rbp), %r12		# M = ni
	mov	-64(%rbp), %r14		# N = nk
	mov	%r14, %r15
	shl	$3, %r15		# L row stride = 8*nk
	mov	-56(%rbp), %rdx		# C = nj
	shl	$3, %rdx		# R/O row stride = 8*nj
	lea	-32(%rdx), %r10		# vector threshold = 8*nj - 32
	mov	16(%rbp), %r8		# L = A
	mov	24(%rbp), %rax		# R = B
	mov	-88(%rbp), %r9		# O = E

	xor	%ebx, %ebx		# i = 0
.Lp1_row:
	xor	%r11d, %r11d		# column byte offset 8*j = 0

# vector column loop: 4 columns (32 bytes) per iteration
.Lp1_vec:
	cmp	%r11, %r10		# while r11 <= r10 (signed)
	jl	.Lp1_tail
	vxorpd	%ymm0, %ymm0, %ymm0	# acc = 0
	mov	%r8, %rsi		# rsi = &L(i,0)
	lea	(%rax,%r11), %rdi	# rdi = &R(0,j)
	mov	%r14, %rcx		# k = N  (N >= 1: do-while)
.Lp1_k:
	vbroadcastsd (%rsi), %ymm1	# L(i,k) in all 4 lanes
	vmovupd	(%rdi), %ymm2		# R(k, j..j+3)
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$8, %rsi		# next element along L row
	add	%rdx, %rdi		# next R row, same columns
	dec	%rcx
	jnz	.Lp1_k
	vmovupd	%ymm0, (%r9,%r11)	# O(i, j..j+3)
	add	$32, %r11
	jmp	.Lp1_vec

# scalar remainder: remaining (C mod 4) columns, one per iteration
.Lp1_tail:
	cmp	%r11, %rdx		# while r11 < rdx
	jle	.Lp1_next
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%r8, %rsi
	lea	(%rax,%r11), %rdi
	mov	%r14, %rcx
.Lp1_ks:
	vmovsd	(%rsi), %xmm1		# L(i,k)
	vmulsd	(%rdi), %xmm1, %xmm1	# * R(k,j)
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rsi
	add	%rdx, %rdi
	dec	%rcx
	jnz	.Lp1_ks
	vmovsd	%xmm0, (%r9,%r11)	# O(i,j)
	add	$8, %r11
	jmp	.Lp1_tail

.Lp1_next:
	add	%r15, %r8		# advance L row base (8*N)
	add	%rdx, %r9		# advance O row base (8*C)
	inc	%rbx
	cmp	%r12, %rbx
	jl	.Lp1_row

# ----------------------------------------------------------------------
# Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
#   M = nj, N = nm, C = nl, L = C, R = D, O = F
# ----------------------------------------------------------------------
	mov	-56(%rbp), %r12		# M = nj
	mov	-80(%rbp), %r14		# N = nm
	mov	%r14, %r15
	shl	$3, %r15		# L row stride = 8*nm
	mov	-72(%rbp), %rdx		# C = nl
	shl	$3, %rdx		# R/O row stride = 8*nl
	lea	-32(%rdx), %r10		# vector threshold = 8*nl - 32
	mov	40(%rbp), %r8		# L = C
	mov	48(%rbp), %rax		# R = D
	mov	32(%rbp), %r9		# O = F

	xor	%ebx, %ebx		# i = 0
.Lp2_row:
	xor	%r11d, %r11d

.Lp2_vec:
	cmp	%r11, %r10
	jl	.Lp2_tail
	vxorpd	%ymm0, %ymm0, %ymm0
	mov	%r8, %rsi
	lea	(%rax,%r11), %rdi
	mov	%r14, %rcx
.Lp2_k:
	vbroadcastsd (%rsi), %ymm1
	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$8, %rsi
	add	%rdx, %rdi
	dec	%rcx
	jnz	.Lp2_k
	vmovupd	%ymm0, (%r9,%r11)
	add	$32, %r11
	jmp	.Lp2_vec

.Lp2_tail:
	cmp	%r11, %rdx
	jle	.Lp2_next
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%r8, %rsi
	lea	(%rax,%r11), %rdi
	mov	%r14, %rcx
.Lp2_ks:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rsi
	add	%rdx, %rdi
	dec	%rcx
	jnz	.Lp2_ks
	vmovsd	%xmm0, (%r9,%r11)
	add	$8, %r11
	jmp	.Lp2_tail

.Lp2_next:
	add	%r15, %r8
	add	%rdx, %r9
	inc	%rbx
	cmp	%r12, %rbx
	jl	.Lp2_row

# ----------------------------------------------------------------------
# Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
#   M = ni, N = nj, C = nl, L = E, R = F, O = G
# ----------------------------------------------------------------------
	mov	-48(%rbp), %r12		# M = ni
	mov	-56(%rbp), %r14		# N = nj
	mov	%r14, %r15
	shl	$3, %r15		# L row stride = 8*nj
	mov	-72(%rbp), %rdx		# C = nl
	shl	$3, %rdx		# R/O row stride = 8*nl
	lea	-32(%rdx), %r10		# vector threshold = 8*nl - 32
	mov	-88(%rbp), %r8		# L = E
	mov	32(%rbp), %rax		# R = F
	mov	56(%rbp), %r9		# O = G

	xor	%ebx, %ebx		# i = 0
.Lp3_row:
	xor	%r11d, %r11d

.Lp3_vec:
	cmp	%r11, %r10
	jl	.Lp3_tail
	vxorpd	%ymm0, %ymm0, %ymm0
	mov	%r8, %rsi
	lea	(%rax,%r11), %rdi
	mov	%r14, %rcx
.Lp3_k:
	vbroadcastsd (%rsi), %ymm1
	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$8, %rsi
	add	%rdx, %rdi
	dec	%rcx
	jnz	.Lp3_k
	vmovupd	%ymm0, (%r9,%r11)
	add	$32, %r11
	jmp	.Lp3_vec

.Lp3_tail:
	cmp	%r11, %rdx
	jle	.Lp3_next
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%r8, %rsi
	lea	(%rax,%r11), %rdi
	mov	%r14, %rcx
.Lp3_ks:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rsi
	add	%rdx, %rdi
	dec	%rcx
	jnz	.Lp3_ks
	vmovsd	%xmm0, (%r9,%r11)
	add	$8, %r11
	jmp	.Lp3_tail

.Lp3_next:
	add	%r15, %r8
	add	%rdx, %r9
	inc	%rbx
	cmp	%r12, %rbx
	jl	.Lp3_row

# ----------------------------------------------------------------------
# Epilogue
# ----------------------------------------------------------------------
	vzeroupper
	add	$56, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
