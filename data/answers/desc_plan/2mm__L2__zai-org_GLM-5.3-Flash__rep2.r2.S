# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Computes D = alpha * A * B * C + beta * D using tmp (ni x nj) as scratch:
#   tmp = alpha * A * B
#   D   = beta * D + tmp * C
#
# GNU assembler, AT&T syntax, x86-64 System V. AVX/AVX2 only (no AVX-512).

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
	push %rax				# 8-byte stack slot to save beta across phase 1

	# Register mapping:
	#   rbx = ni, rbp = nj, r12 = nk, r13 = nl
	#   r14 = A base, r15 = tmp base, r10 = B base, r11 = C base
	#   caller-saved: rdi, rsi, rdx, rcx, rax, r8, r9 as running pointers
	# beta must survive phase 1 (whose vector work clobbers xmm1), so it is
	# kept in the stack slot at (%rsp) and reloaded at the start of phase 2.
	# On entry rsp%16 = 8; after 7 pushes the stack args sit at:
	#   B: 64(%rsp), C: 72(%rsp), D: 80(%rsp)
	vmovsd %xmm1, (%rsp)			# save beta
	mov %rdi, %rbx				# ni
	mov %rsi, %rbp				# nj
	mov %rdx, %r12				# nk
	mov %rcx, %r13				# nl
	mov %r9,  %r14				# A
	mov %r8,  %r15				# tmp
	mov 64(%rsp), %r10			# B
	mov 72(%rsp), %r11			# C

	vbroadcastsd %xmm0, %ymm0		# ymm0 = alpha in all lanes

	# ================= Phase 1: tmp = alpha * A * B =================
	mov %rbx, %r9				# i counter (ni)
	mov %r15, %r8				# tmp row pointer
	mov %r14, %rsi				# A row pointer
.Lp1_i:
	# -- zero the whole tmp row (nj doubles at r8)
	vxorpd %ymm4, %ymm4, %ymm4
	mov %r8, %rdx
	mov %rbp, %rcx
	shr $2, %rcx				# nj / 4 block count
	test %rcx, %rcx
	jz .Lp1_zt
.Lp1_zb:
	vmovupd %ymm4, (%rdx)
	add $32, %rdx
	dec %rcx
	jnz .Lp1_zb
.Lp1_zt:
	mov %rbp, %rcx
	and $3, %rcx				# nj & 3 tail count
	jz .Lp1_zd
.Lp1_zt2:
	vmovsd %xmm4, (%rdx)
	add $8, %rdx
	dec %rcx
	jnz .Lp1_zt2
.Lp1_zd:
	# -- accumulate over k: tmp_row[j] += (alpha*A(i,k)) * B(k,j)
	mov %r10, %rdi				# B row pointer (B + k*nj*8)
	mov %r12, %rax				# k counter (nk)
.Lp1_k:
	vbroadcastsd (%rsi), %ymm1		# A(i,k) in all lanes
	vmulpd %ymm0, %ymm1, %ymm1		# ymm1 = alpha * A(i,k)
	add $8, %rsi				# next A element
	mov %rbp, %rcx
	shr $2, %rcx				# nj / 4
	mov %r8, %rdx				# reset tmp row pointer
	test %rcx, %rcx
	jz .Lp1_kt
.Lp1_kb:
	vmovupd (%rdi), %ymm2			# ymm2 = B(k, j..j+3)
	vmulpd %ymm1, %ymm2, %ymm2		# ymm2 = B * (alpha*A(i,k))
	vaddpd (%rdx), %ymm2, %ymm3		# ymm3 = ymm2 + tmp row
	vmovupd %ymm3, (%rdx)
	add $32, %rdi
	add $32, %rdx
	dec %rcx
	jnz .Lp1_kb
.Lp1_kt:
	mov %rbp, %rcx
	and $3, %rcx				# nj & 3
	jz .Lp1_kd
.Lp1_kt2:
	vmovsd (%rdi), %xmm2			# xmm2 = B(k,j)
	vmulsd %xmm1, %xmm2, %xmm2		# xmm2 = B * (alpha*A(i,k)) (low lane)
	vaddsd (%rdx), %xmm2, %xmm2		# xmm2 += tmp(i,j)
	vmovsd %xmm2, (%rdx)
	add $8, %rdi
	add $8, %rdx
	dec %rcx
	jnz .Lp1_kt2
.Lp1_kd:
	dec %rax
	jnz .Lp1_k
	# rdi has advanced by nk*nj*8 through B; rsi advanced by nk*8 (one A row)
	lea (%r8,%rbp,8), %r8			# next tmp row
	dec %r9
	jnz .Lp1_i

	# ================= Phase 2: D = beta * D + tmp * C =================
	vmovsd (%rsp), %xmm1			# reload beta (xmm1 was clobbered in phase 1)
	vbroadcastsd %xmm1, %ymm0		# ymm0 = beta in all lanes
	mov %rbx, %r9				# i counter (ni)
	mov %r15, %r8				# tmp row pointer (reset)
	mov 80(%rsp), %rdi			# D row pointer (rdi was clobbered in phase 1)
.Lp2_i:
	# -- scale the whole D row by beta (must precede the C accumulation)
	mov %r13, %rcx
	shr $2, %rcx				# nl / 4
	mov %rdi, %rdx
	test %rcx, %rcx
	jz .Lp2_st
.Lp2_sb:
	vmovupd (%rdx), %ymm2
	vmulpd %ymm0, %ymm2, %ymm2		# ymm2 = beta * D row
	vmovupd %ymm2, (%rdx)
	add $32, %rdx
	dec %rcx
	jnz .Lp2_sb
.Lp2_st:
	mov %r13, %rcx
	and $3, %rcx				# nl & 3
	jz .Lp2_sd
.Lp2_st2:
	vmovsd (%rdx), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2		# xmm2 = beta * D(i,l)
	vmovsd %xmm2, (%rdx)
	add $8, %rdx
	dec %rcx
	jnz .Lp2_st2
.Lp2_sd:
	# -- accumulate over j: D_row[l] += tmp(i,j) * C(j,l)
	mov %r8,  %r10				# running pointer to tmp(i,j)
	mov %r11, %rsi				# C row pointer (C + j*nl*8)
	mov %rbp, %rax				# j counter (nj)
.Lp2_j:
	vbroadcastsd (%r10), %ymm1		# tmp(i,j) in all lanes
	add $8, %r10
	mov %r13, %rcx
	shr $2, %rcx				# nl / 4
	mov %rdi, %rdx				# reset D row pointer
	test %rcx, %rcx
	jz .Lp2_jt
.Lp2_jb:
	vmovupd (%rsi), %ymm2			# ymm2 = C(j, l..l+3)
	vmulpd %ymm1, %ymm2, %ymm2		# ymm2 = C * tmp(i,j)
	vaddpd (%rdx), %ymm2, %ymm3		# ymm3 = ymm2 + beta*D row
	vmovupd %ymm3, (%rdx)
	add $32, %rsi
	add $32, %rdx
	dec %rcx
	jnz .Lp2_jb
.Lp2_jt:
	mov %r13, %rcx
	and $3, %rcx				# nl & 3
	jz .Lp2_jn
.Lp2_jt2:
	vmovsd (%rsi), %xmm2			# xmm2 = C(j,l)
	vmulsd %xmm1, %xmm2, %xmm2		# xmm2 = C * tmp(i,j) (low lane)
	vaddsd (%rdx), %xmm2, %xmm2		# xmm2 += beta*D(i,l)
	vmovsd %xmm2, (%rdx)
	add $8, %rsi
	add $8, %rdx
	dec %rcx
	jnz .Lp2_jt2
.Lp2_jn:
	# rsi advanced exactly nl*8 per j iteration -> already at next C row
	dec %rax
	jnz .Lp2_j
	# advance D row and tmp row for next i
	lea (%rdi,%r13,8), %rdi
	lea (%r8,%rbp,8), %r8
	dec %r9
	jnz .Lp2_i

	vzeroupper
	pop %rax				# discard beta slot
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size mm2, .-mm2
