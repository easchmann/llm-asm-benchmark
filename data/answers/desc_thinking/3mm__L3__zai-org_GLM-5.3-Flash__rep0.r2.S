# mm3: G = (A*B) * (C*D)
#   E = A * B   (ni x nj)
#   F = C * D   (nj x nl)
#   G = E * F   (ni x nl)
	.text
	.globl mm3
mm3:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	sub $32, %rsp

	# save scalars in the sub-$32 local area (rbp-64 .. rbp-33),
	# never touching the pushed callee-saved registers
	mov %rcx, -40(%rbp)        # nl
	mov %r8, -48(%rbp)         # nm
	mov %r9, -56(%rbp)         # E base

	vxorpd %ymm15, %ymm15, %ymm15   # zero vector (ymm15 = 0)

	# ---------------- Phase 1: E = A * B ----------------
	mov 16(%rbp), %r13         # A base
	mov 24(%rbp), %r14         # B base
	mov %r9, %r12              # E row pointer (row i)
	xor %ebx, %ebx             # i = 0
.Lp1_i:
	cmp %rdi, %rbx
	jae .Lp1_done

	# zero E row (nj doubles)
	mov %r12, %rax
	lea (%r12,%rsi,8), %r11
.Lz1v:
	mov %r11, %r10
	sub %rax, %r10
	cmp $32, %r10
	jb .Lz1t
	vmovupd %ymm15, (%rax)
	add $32, %rax
	jmp .Lz1v
.Lz1t:
	cmp %r11, %rax
	jae .Lp1_zdone
	vmovsd %xmm15, (%rax)
	add $8, %rax
	jmp .Lz1t
.Lp1_zdone:

	xor %ecx, %ecx             # k = 0 ; rdx = nk
.Lp1_k:
	cmp %rdx, %rcx
	jae .Lp1_kdone
	vbroadcastsd (%r13,%rcx,8), %ymm0     # a = A[i][k]
	mov %rcx, %rax
	imul %rsi, %rax                        # B row offset = k * nj
	lea (%r14,%rax,8), %rax                # B row k
	mov %rsi, %r11
	and $-4, %r11
	xor %r10d, %r10d                       # j = 0
.Lp1_v:
	cmp %r11, %r10
	jae .Lp1_t
	vmovupd (%rax,%r10,8), %ymm1           # B[k][j..j+3]
	vmovupd (%r12,%r10,8), %ymm2           # E[i][j..j+3]
	vmulpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%r12,%r10,8)
	add $4, %r10
	jmp .Lp1_v
.Lp1_t:
	cmp %rsi, %r10
	jae .Lp1_knext
	vmovsd (%r12,%r10,8), %xmm1
	vmulsd (%rax,%r10,8), %xmm0, %xmm3
	vaddsd %xmm3, %xmm1, %xmm1
	vmovsd %xmm1, (%r12,%r10,8)
	inc %r10
	jmp .Lp1_t
.Lp1_knext:
	inc %rcx
	jmp .Lp1_k
.Lp1_kdone:
	lea (%r12,%rsi,8), %r12   # E += nj
	lea (%r13,%rdx,8), %r13   # A += nk
	inc %rbx
	jmp .Lp1_i
.Lp1_done:

	# ---------------- Phase 2: F = C * D ----------------
	mov 32(%rbp), %r12         # F base
	mov 40(%rbp), %r13         # C base
	mov 48(%rbp), %r14         # D base
	mov -40(%rbp), %r9         # r9 = nl
	mov -48(%rbp), %rdx        # rdx = nm
	xor %ebx, %ebx             # j = 0 ; rsi = nj
.Lp2_i:
	cmp %rsi, %rbx
	jae .Lp2_done

	# zero F row (nl doubles)
	mov %r12, %rax
	lea (%r12,%r9,8), %r11
.Lz2v:
	mov %r11, %r10
	sub %rax, %r10
	cmp $32, %r10
	jb .Lz2t
	vmovupd %ymm15, (%rax)
	add $32, %rax
	jmp .Lz2v
.Lz2t:
	cmp %r11, %rax
	jae .Lp2_zdone
	vmovsd %xmm15, (%rax)
	add $8, %rax
	jmp .Lz2t
.Lp2_zdone:

	xor %ecx, %ecx             # m = 0
.Lp2_m:
	cmp %rdx, %rcx
	jae .Lp2_mdone
	vbroadcastsd (%r13,%rcx,8), %ymm0     # c = C[j][m]
	mov %rcx, %rax
	imul %r9, %rax                         # D row offset = m * nl
	lea (%r14,%rax,8), %rax                # D row m
	mov %r9, %r11
	and $-4, %r11
	xor %r10d, %r10d                       # l = 0
.Lp2_v:
	cmp %r11, %r10
	jae .Lp2_t
	vmovupd (%rax,%r10,8), %ymm1
	vmovupd (%r12,%r10,8), %ymm2
	vmulpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%r12,%r10,8)
	add $4, %r10
	jmp .Lp2_v
.Lp2_t:
	cmp %r9, %r10
	jae .Lp2_mnext
	vmovsd (%r12,%r10,8), %xmm1
	vmulsd (%rax,%r10,8), %xmm0, %xmm3
	vaddsd %xmm3, %xmm1, %xmm1
	vmovsd %xmm1, (%r12,%r10,8)
	inc %r10
	jmp .Lp2_t
.Lp2_mnext:
	inc %rcx
	jmp .Lp2_m
.Lp2_mdone:
	lea (%r12,%r9,8), %r12     # F += nl
	lea (%r13,%rdx,8), %r13    # C += nm
	inc %rbx
	jmp .Lp2_i
.Lp2_done:

	# ---------------- Phase 3: G = E * F ----------------
	mov 56(%rbp), %r12         # G base
	mov -56(%rbp), %r13        # E base
	mov 32(%rbp), %r14         # F base
	mov -40(%rbp), %rdx        # rdx = nl
	xor %ebx, %ebx             # i = 0 ; rsi = nj ; rdi = ni
.Lp3_i:
	cmp %rdi, %rbx
	jae .Lp3_done

	# zero G row (nl doubles)
	mov %r12, %rax
	lea (%r12,%rdx,8), %r11
.Lz3v:
	mov %r11, %r10
	sub %rax, %r10
	cmp $32, %r10
	jb .Lz3t
	vmovupd %ymm15, (%rax)
	add $32, %rax
	jmp .Lz3v
.Lz3t:
	cmp %r11, %rax
	jae .Lp3_zdone
	vmovsd %xmm15, (%rax)
	add $8, %rax
	jmp .Lz3t
.Lp3_zdone:

	xor %ecx, %ecx             # k = 0
.Lp3_k:
	cmp %rsi, %rcx
	jae .Lp3_kdone
	vbroadcastsd (%r13,%rcx,8), %ymm0     # e = E[i][k]
	mov %rcx, %rax
	imul %rdx, %rax                        # F row offset = k * nl
	lea (%r14,%rax,8), %rax                # F row k
	mov %rdx, %r11
	and $-4, %r11
	xor %r10d, %r10d                       # l = 0
.Lp3_v:
	cmp %r11, %r10
	jae .Lp3_t
	vmovupd (%rax,%r10,8), %ymm1
	vmovupd (%r12,%r10,8), %ymm2
	vmulpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%r12,%r10,8)
	add $4, %r10
	jmp .Lp3_v
.Lp3_t:
	cmp %rdx, %r10
	jae .Lp3_knext
	vmovsd (%r12,%r10,8), %xmm1
	vmulsd (%rax,%r10,8), %xmm0, %xmm3
	vaddsd %xmm3, %xmm1, %xmm1
	vmovsd %xmm1, (%r12,%r10,8)
	inc %r10
	jmp .Lp3_t
.Lp3_knext:
	inc %rcx
	jmp .Lp3_k
.Lp3_kdone:
	lea (%r12,%rdx,8), %r12    # G += nl
	lea (%r13,%rsi,8), %r13    # E += nj
	inc %rbx
	jmp .Lp3_i
.Lp3_done:

	vzeroupper
	add $32, %rsp
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
