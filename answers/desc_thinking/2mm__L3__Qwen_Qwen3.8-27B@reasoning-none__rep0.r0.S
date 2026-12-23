	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# D = alpha * (A*B) * C + beta * D

mm2:
	push rbp
	mov  rbp, rsp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push r11
	push r10
	sub  rsp, 16

	# Args from stack (7th, 8th, 9th integer/pointer args)
	mov  r12, [rbp+8]     # B
	mov  r13, [rbp+16]    # C
	mov  r14, [rbp+24]    # D

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# xmm0=alpha, xmm1=beta
	movsd [rbp-8],  xmm0   # spill alpha
	movsd [rbp-16], xmm1   # spill beta

	cmp  rdi, 0
	jle  .exit
	cmp  rsi, 0
	jle  .exit
	cmp  rdx, 0
	jle  .exit
	cmp  rcx, 0
	jle  .exit

	# ===== Step 1: tmp = A * B =====
	# A: ni x nk, B: nk x nj, tmp: ni x nj
	mov  rbx, 0           # i
.s1_i:
	cmp  rbx, rdi
	jae  .s1_done

	# A_row = A + i*nk
	mov  r15, rdx
	imul r15, rbx
	lea  r15, [r9 + r15*8]   # A_row byte addr

	# tmp_row = tmp + i*nj
	mov  r11, rsi
	imul r11, rbx
	lea  r11, [r8 + r11*8]   # tmp_row byte addr

	mov  r13, 0           # j
	sbb  r13, r13         # j=0 (clean, no overflow issues)
	mov  r13, 0
.s1_j:
	cmp  r13, rsi
	jae  .s1_j_done

	xorps xmm0, xmm0      # acc = 0

	mov  r14, 0           # k
.s1_k:
	cmp  r14, rdx
	jae  .s1_k_done

	# A[i][k] = *(A_row + k*8)
	lea  r10, [r15 + r14*8]
	movsd xmm1, [r10]

	# B[k][j] = *(B + (k*nj + j)*8)
	mov  r10, r14
	imul r10, rsi          # k*nj
	add  r10, r13          # + j
	shl  r10, 3            # *8
	lea  r10, [r12 + r10]  # &B[k][j]
	movsd xmm2, [r10]

	mulsd xmm1, xmm2       # A[i][k] * B[k][j]
	addsd xmm0, xmm1

	inc  r14
	jmp  .s1_k
.s1_k_done:

	# Store tmp[i][j]
	lea  r10, [r11 + r13*8]
	movsd [r10], xmm0

	inc  r13
	jmp  .s1_j
.s1_j_done:

	inc  rbx
	jmp  .s1_i
.s1_done:

	# ===== Step 2: D = alpha*(tmp*C) + beta*D =====
	# tmp: ni x nj, C: nj x nl, D: ni x nl
	mov  rbx, 0           # i
.s2_i:
	cmp  rbx, rdi
	jae  .s2_done

	# tmp_row = tmp + i*nj
	mov  r15, rsi
	imul r15, rbx
	lea  r15, [r8 + r15*8]

	# D_row = D + i*nl
	mov  r11, rcx
	imul r11, rbx
	lea  r11, [r14 + r11*8]

	mov  r13, 0           # l
.s2_l:
	cmp  r13, rcx
	jae  .s2_l_done

	xorps xmm0, xmm0      # acc = 0

	mov  r14, 0           # j
.s2_j:
	cmp  r14, rsi
	jae  .s2_j_done

	# tmp[i][j]
	lea  r10, [r15 + r14*8]
	movsd xmm1, [r10]

	# C[j][l] = *(C + (j*nl + l)*8)
	mov  r10, r14
	imul r10, rcx          # j*nl
	add  r10, r13          # + l
	shl  r10, 3
	lea  r10, [r13 + r10]  # &C[j][l]
	movsd xmm2, [r10]

	mulsd xmm1, xmm2
	addsd xmm0, xmm1

	inc  r14
	jmp  .s2_j
.s2_j_done:

	# acc *= alpha
	movsd xmm1, [rbp-8]
	mulsd xmm0, xmm1

	# D[i][l] *= beta, then add
	lea  r10, [r11 + r13*8]
	movsd xmm1, [r10]
	movsd xmm2, [rbp-16]   # beta
	mulsd xmm1, xmm2
	addsd xmm0, xmm1

	movsd [r10], xmm0

	inc  r13
	jmp  .s2_l
.s2_l_done:

	inc  rbx
	jmp  .s2_i
.s2_done:

.exit:
	add  rsp, 16
	pop  r10
	pop  r11
	pop  r15
	pop  r14
	pop  r13
	pop  r12
	pop  rbx
	leave
	ret

	.size mm2, .-mm2
