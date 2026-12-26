# mm3.S — G = (A*B) * (C*D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
# Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
# Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# Each phase uses the same accumulation scheme: for every output row,
# the row is zeroed, then for each multiplier along the depth dimension
# the scalar is broadcast and multiplied with the corresponding source
# row and added into the destination row (4 doubles at a time with AVX,
# remainder handled 1 at a time with scalar SSE2 ops).

	.text
	.globl mm3
	.type mm3, @function
mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbx		# rbx = ni
	mov	%rsi, %r12		# r12 = nj
	mov	%rcx, %r13		# r13 = nl
	mov	%r9,  %r14		# r14 = E

# ---------------- Phase 1: E = A * B ----------------
	mov	%r14, %r15		# r15 = current E row
	mov	%rdx, %r11		# r11 = nk
	mov	16(%rbp), %rsi		# rsi = current A element (row start)
	mov	%r12, %r10
	and	$-4, %r10		# r10 = nj & ~3
	xor	%rdx, %rdx		# i = 0
.L1_row:
	mov	24(%rbp), %rdi		# rdi = current B row
	xor	%r9, %r9		# k = 0
	vpxor	%xmm0, %xmm0, %xmm0	# zero E row [j = 0 .. nj)
	xor	%rax, %rax
.L1_zq:
	cmp	%r10, %rax
	jae	.L1_zr
	vmovupd	%ymm0, (%r15,%rax,8)
	add	$4, %rax
	jmp	.L1_zq
.L1_zr:
	cmp	%r12, %rax
	jae	.L1_zd
	movsd	%xmm0, (%r15,%rax,8)
	inc	%rax
	jmp	.L1_zr
.L1_zd:
.L1_k:
	vbroadcastsd (%rsi), %ymm0	# ymm0 = A[i][k]
	xor	%rax, %rax
.L1_jq:					# 4-wide blocks
	cmp	%r10, %rax
	jae	.L1_jr
	vmovupd	(%rdi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	add	$4, %rax
	jmp	.L1_jq
.L1_jr:					# remainder, 1 at a time
	cmp	%r12, %rax
	jae	.L1_je
	movsd	(%rdi,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r15,%rax,8), %xmm1
	movsd	%xmm1, (%r15,%rax,8)
	inc	%rax
	jmp	.L1_jr
.L1_je:
	add	$8, %rdi		# next B row
	add	$8, %rsi		# next A element
	inc	%r9
	cmp	%r11, %r9
	jb	.L1_k
	lea	(%r15,%r12,8), %r15	# E row += nj
	inc	%rdx
	cmp	%rbx, %rdx
	jb	.L1_row

# ---------------- Phase 2: F = C * D ----------------
	mov	32(%rbp), %r15		# r15 = current F row
	mov	40(%rbp), %rsi		# rsi = current C element (row start)
	mov	%r8, %r11		# r11 = nm
	mov	%r13, %r10
	and	$-4, %r10		# r10 = nl & ~3
	xor	%rdx, %rdx		# j = 0
.L2_row:
	mov	48(%rbp), %rdi		# rdi = current D row
	xor	%r9, %r9		# m = 0
	vpxor	%xmm0, %xmm0, %xmm0	# zero F row [l = 0 .. nl)
	xor	%rax, %rax
.L2_zq:
	cmp	%r10, %rax
	jae	.L2_zr
	vmovupd	%ymm0, (%r15,%rax,8)
	add	$4, %rax
	jmp	.L2_zq
.L2_zr:
	cmp	%r13, %rax
	jae	.L2_zd
	movsd	%xmm0, (%r15,%rax,8)
	inc	%rax
	jmp	.L2_zr
.L2_zd:
.L2_k:
	vbroadcastsd (%rsi), %ymm0	# ymm0 = C[j][m]
	xor	%rax, %rax
.L2_jq:					# 4-wide blocks
	cmp	%r10, %rax
	jae	.L2_jr
	vmovupd	(%rdi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	add	$4, %rax
	jmp	.L2_jq
.L2_jr:					# remainder, 1 at a time
	cmp	%r13, %rax
	jae	.L2_je
	movsd	(%rdi,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r15,%rax,8), %xmm1
	movsd	%xmm1, (%r15,%rax,8)
	inc	%rax
	jmp	.L2_jr
.L2_je:
	add	$8, %rdi		# next D row
	add	$8, %rsi		# next C element
	inc	%r9
	cmp	%r11, %r9
	jb	.L2_k
	lea	(%r15,%r13,8), %r15	# F row += nl
	inc	%rdx
	cmp	%r12, %rdx
	jb	.L2_row

# ---------------- Phase 3: G = E * F ----------------
	mov	56(%rbp), %r15		# r15 = current G row
	mov	%r14, %rsi		# rsi = current E element (row start)
	mov	%r12, %r11		# r11 = nj (depth)
	xor	%rdx, %rdx		# i = 0
.L3_row:
	mov	32(%rbp), %rdi		# rdi = current F row
	xor	%r9, %r9		# j = 0
	vpxor	%xmm0, %xmm0, %xmm0	# zero G row (contents undefined)
	xor	%rax, %rax
.L3_zq:
	cmp	%r10, %rax
	jae	.L3_zr
	vmovupd	%ymm0, (%r15,%rax,8)
	add	$4, %rax
	jmp	.L3_zq
.L3_zr:
	cmp	%r13, %rax
	jae	.L3_zd
	movsd	%xmm0, (%r15,%rax,8)
	inc	%rax
	jmp	.L3_zr
.L3_zd:
.L3_k:
	vbroadcastsd (%rsi), %ymm0	# ymm0 = E[i][j]
	xor	%rax, %rax
.L3_jq:					# 4-wide blocks
	cmp	%r10, %rax
	jae	.L3_jr
	vmovupd	(%rdi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	add	$4, %rax
	jmp	.L3_jq
.L3_jr:					# remainder, 1 at a time
	cmp	%r13, %rax
	jae	.L3_je
	movsd	(%rdi,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r15,%rax,8), %xmm1
	movsd	%xmm1, (%r15,%rax,8)
	inc	%rax
	jmp	.L3_jr
.L3_je:
	add	$8, %rdi		# next F row
	add	$8, %rsi		# next E element
	inc	%r9
	cmp	%r11, %r9
	jb	.L3_k
	lea	(%r15,%r13,8), %r15	# G row += nl
	inc	%rdx
	cmp	%rbx, %rdx
	jb	.L3_row

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
