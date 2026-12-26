# mm3: G = (A*B)*(C*D)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# Uses AVX (256-bit vmulpd/vaddpd, no FMA needed, no CPU dispatch required).
#
# E = A*B  (ni x nk * nk x nj),  F = C*D  (nj x nm * nm x nl),  G = E*F (ni x nj * nj x nl)
# Each stage: for each output row: zero row, then for each contraction index k
# add broadcast scalar times the RHS row (contiguous vector ops), with a scalar
# tail so nothing is ever written past the end of a declared row.

	.text
	.globl mm3
	.type  mm3, @function
mm3:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub  $16, %rsp			# small frame: nl, nm

	# Stack argument offsets after 6 pushes + 16 bytes of local frame:
	#   A: 72(%rsp)  B: 80(%rsp)  F: 88(%rsp)  C: 96(%rsp)
	#   D: 104(%rsp) G: 112(%rsp)
	mov  %rcx, (%rsp)		# save nl
	mov  %r8, 8(%rsp)		# save nm
	mov  %r9,  %r12			# r12 = E
	mov  88(%rsp),  %r13		# r13 = F
	mov  112(%rsp), %r14		# r14 = G
	mov  %rdi, %r15			# r15 = ni
	mov  %rsi, %rbx			# rbx = nj

########################################################################
# Stage 1: E = A * B
#   rows = ni (r15), depth = nk (r11), width = nj (rbx)
#   OUT = E (r12), LHS = A (r9, row stride 8*nk), RHS = B (r10, row stride 8*nj)
########################################################################
	mov  72(%rsp), %r9		# r9  = A
	mov  80(%rsp), %r10		# r10 = B
	mov  %rdx, %r11			# r11 = nk
	xor  %edi, %edi			# i = 0
.Ls1_row:
	cmp  %r15, %rdi
	jae  .Ls1_end
	# rbp = rowE = E + 8*nj*i
	mov  %rbx, %rax
	imul %rdi, %rax
	lea  (%r12,%rax,8), %rbp
	# rsi = rowA = A + 8*nk*i
	mov  %r11, %rsi
	imul %rdi, %rsi
	lea  (%r9, %rsi,8), %rsi
	# ---- zero the output row (vector blocks + scalar tail) ----
	vxorpd %ymm2, %ymm2, %ymm2
	mov  %rbp, %rdx			# zero pointer
	mov  %rbx, %rcx
	shr  $2, %rcx			# block count = nj/4
	jz   .Ls1_zt
.Ls1_zv:
	vmovupd %ymm2, (%rdx)
	add  $32, %rdx
	dec  %rcx
	jnz  .Ls1_zv
.Ls1_zt:
	mov  %rbx, %rcx
	and  $3, %rcx			# tail count = nj & 3
	jz   .Ls1_zd
.Ls1_zs:
	vmovsd %xmm2, (%rdx)
	add  $8, %rdx
	dec  %rcx
	jnz  .Ls1_zs
.Ls1_zd:
	xor  %edx, %edx			# k = 0
.Ls1_d:
	cmp  %r11, %rdx
	jae  .Ls1_dnext
	vbroadcastsd (%rsi,%rdx,8), %ymm1	# s = A[i][k]
	# rcx = rowB = B + 8*nj*k
	mov  %rbx, %rcx
	imul %rdx, %rcx
	lea  (%r10,%rcx,8), %rcx
	mov  %rbp, %rax			# rax = current output pointer
	mov  %rbx, %r8
	shr  $2, %r8			# vector block count
	test %r8, %r8
	jz   .Ls1_t
.Ls1_v:
	vmovupd (%rax), %ymm3
	vmovupd (%rcx), %ymm0
	vmulpd  %ymm1, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm3, %ymm3
	vmovupd %ymm3, (%rax)
	add  $32, %rax
	add  $32, %rcx
	dec  %r8
	jnz  .Ls1_v
.Ls1_t:
	# rax already points at the tail of the output row
	mov  %rbx, %r8
	and  $3, %r8
	jz   .Ls1_dn
.Ls1_s:
	vmovsd (%rax), %xmm3
	vmovsd (%rcx), %xmm0
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm3, %xmm3
	vmovsd %xmm3, (%rax)
	add  $8, %rax
	add  $8, %rcx
	dec  %r8
	jnz  .Ls1_s
.Ls1_dn:
	inc  %rdx
	jmp  .Ls1_d
.Ls1_dnext:
	inc  %rdi
	jmp  .Ls1_row
.Ls1_end:

########################################################################
# Stage 2: F = C * D
#   rows = nj (rbx), depth = nm (r11), width = nl (on stack)
#   OUT = F (r13), LHS = C (r9, row stride 8*nm), RHS = D (r10, row stride 8*nl)
########################################################################
	mov  8(%rsp),  %r11		# r11 = nm
	mov  96(%rsp), %r9		# r9  = C
	mov  104(%rsp),%r10		# r10 = D
	xor  %edi, %edi			# i = 0
.Ls2_row:
	cmp  %rbx, %rdi
	jae  .Ls2_end
	# rbp = rowF = F + 8*nl*i
	mov  (%rsp), %rax		# nl
	imul %rdi, %rax
	lea  (%r13,%rax,8), %rbp
	# rsi = rowC = C + 8*nm*i
	mov  %r11, %rax
	imul %rdi, %rax
	lea  (%r9, %rax,8), %rsi
	# ---- zero the output row ----
	vxorpd %ymm2, %ymm2, %ymm2
	mov  %rbp, %rdx
	mov  (%rsp), %rcx		# nl
	shr  $2, %rcx
	jz   .Ls2_zt
.Ls2_zv:
	vmovupd %ymm2, (%rdx)
	add  $32, %rdx
	dec  %rcx
	jnz  .Ls2_zv
.Ls2_zt:
	mov  (%rsp), %rcx
	and  $3, %rcx
	jz   .Ls2_zd
.Ls2_zs:
	vmovsd %xmm2, (%rdx)
	add  $8, %rdx
	dec  %rcx
	jnz  .Ls2_zs
.Ls2_zd:
	xor  %edx, %edx			# k = 0
.Ls2_d:
	cmp  %r11, %rdx
	jae  .Ls2_dnext
	vbroadcastsd (%rsi,%rdx,8), %ymm1	# s = C[j][k]
	# rcx = rowD = D + 8*nl*k
	mov  (%rsp), %rax		# nl
	imul %rdx, %rax
	lea  (%r10,%rax,8), %rcx
	mov  %rbp, %rax
	mov  (%rsp), %r8
	shr  $2, %r8
	test %r8, %r8
	jz   .Ls2_t
.Ls2_v:
	vmovupd (%rax), %ymm3
	vmovupd (%rcx), %ymm0
	vmulpd  %ymm1, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm3, %ymm3
	vmovupd %ymm3, (%rax)
	add  $32, %rax
	add  $32, %rcx
	dec  %r8
	jnz  .Ls2_v
.Ls2_t:
	mov  (%rsp), %r8
	and  $3, %r8
	jz   .Ls2_dn
.Ls2_s:
	vmovsd (%rax), %xmm3
	vmovsd (%rcx), %xmm0
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm3, %xmm3
	vmovsd %xmm3, (%rax)
	add  $8, %rax
	add  $8, %rcx
	dec  %r8
	jnz  .Ls2_s
.Ls2_dn:
	inc  %rdx
	jmp  .Ls2_d
.Ls2_dnext:
	inc  %rdi
	jmp  .Ls2_row
.Ls2_end:

########################################################################
# Stage 3: G = E * F
#   rows = ni (r15), depth = nj (r11), width = nl (on stack)
#   OUT = G (r14), LHS = E (r12, row stride 8*nj), RHS = F (r13, row stride 8*nl)
########################################################################
	mov  %rbx, %r11			# r11 = nj (contraction depth)
	xor  %edi, %edi			# i = 0
.Ls3_row:
	cmp  %r15, %rdi
	jae  .Ls3_end
	# rbp = rowG = G + 8*nl*i
	mov  (%rsp), %rax		# nl
	imul %rdi, %rax
	lea  (%r14,%rax,8), %rbp
	# rsi = rowE = E + 8*nj*i
	mov  %rbx, %rax
	imul %rdi, %rax
	lea  (%r12,%rax,8), %rsi
	# ---- zero the output row (this also initializes the undefined G) ----
	vxorpd %ymm2, %ymm2, %ymm2
	mov  %rbp, %rdx
	mov  (%rsp), %rcx		# nl
	shr  $2, %rcx
	jz   .Ls3_zt
.Ls3_zv:
	vmovupd %ymm2, (%rdx)
	add  $32, %rdx
	dec  %rcx
	jnz  .Ls3_zv
.Ls3_zt:
	mov  (%rsp), %rcx
	and  $3, %rcx
	jz   .Ls3_zd
.Ls3_zs:
	vmovsd %xmm2, (%rdx)
	add  $8, %rdx
	dec  %rcx
	jnz  .Ls3_zs
.Ls3_zd:
	xor  %edx, %edx			# k = 0
.Ls3_d:
	cmp  %r11, %rdx
	jae  .Ls3_dnext
	vbroadcastsd (%rsi,%rdx,8), %ymm1	# s = E[i][k]
	# rcx = rowF = F + 8*nl*k
	mov  (%rsp), %rax		# nl
	imul %rdx, %rax
	lea  (%r13,%rax,8), %rcx
	mov  %rbp, %rax
	mov  (%rsp), %r8
	shr  $2, %r8
	test %r8, %r8
	jz   .Ls3_t
.Ls3_v:
	vmovupd (%rax), %ymm3
	vmovupd (%rcx), %ymm0
	vmulpd  %ymm1, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm3, %ymm3
	vmovupd %ymm3, (%rax)
	add  $32, %rax
	add  $32, %rcx
	dec  %r8
	jnz  .Ls3_v
.Ls3_t:
	mov  (%rsp), %r8
	and  $3, %r8
	jz   .Ls3_dn
.Ls3_s:
	vmovsd (%rax), %xmm3
	vmovsd (%rcx), %xmm0
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm3, %xmm3
	vmovsd %xmm3, (%rax)
	add  $8, %rax
	add  $8, %rcx
	dec  %r8
	jnz  .Ls3_s
.Ls3_dn:
	inc  %rdx
	jmp  .Ls3_d
.Ls3_dnext:
	inc  %rdi
	jmp  .Ls3_row
.Ls3_end:

	vzeroupper
	add  $16, %rsp
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbp
	pop  %rbx
	ret
	.size mm3, .-mm3
