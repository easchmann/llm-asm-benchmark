	.text
	.globl mm2
	.type mm2, @function

mm2:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push r8
	push r9
	push r10
	push r11
	push rdi
	push rsi
	push rdx
	push rcx
	sub rsp, 16

	# Save xmm6 and xmm7
	movaps [rsp+8], xmm6
	movaps [rsp+0], xmm7

	mov rbp, rsp

	# Load arguments
	# After pushes, the original stack pointer is at rbp + 112
	# rbp+112: rcx (nl)
	# rbp+120: rdx (nk)
	# rbp+128: rsi (nj)
	# rbp+136: rdi (ni)
	# rbp+144: r11
	# rbp+152: r10
	# rbp+160: r9 (A)
	# rbp+168: r8 (tmp)
	# rbp+176: r15
	# rbp+184: r14
	# rbp+192: r13
	# rbp+200: r12
	# rbp+208: rbx
	# rbp+216: rbp
	# rbp+224: return address
	# rbp+232: B (original [rsp+8])
	# rbp+240: C (original [rsp+16])
	# rbp+248: D (original [rsp+24])

	mov rax, [rbp+136]      # rax = ni
	mov rbx, [rbp+128]      # rbx = nj
	mov r12, [rbp+120]      # r12 = nk
	mov r13, [rbp+112]      # r13 = nl
	mov r14, [rbp+168]      # r14 = tmp
	mov r15, [rbp+160]      # r15 = A
	mov r8, [rbp+232]       # r8 = B
	mov r9, [rbp+240]       # r9 = C
	mov r10, [rbp+248]      # r10 = D
	# xmm0 = alpha, xmm1 = beta

	# Step 1: tmp = alpha * (A * B)
	# tmp[i][j] = alpha * sum_{k} A[i][k] * B[k][j]

	mov r11, 0             # i = 0
.Li_loop1:
	cmp r11, rax
	jge .Lstep1_done

	# Compute base for row i in A: &A[i][0] = A + i*nk*8
	mov r12r, r11
	imul r12r, r12         # i * nk
	shl r12r, 3            # i * nk * 8
	add r12r, r15          # &A[i][0]

	# Compute base for row i in tmp: &tmp[i][0] = tmp + i*nj*8
	mov r13r, r11
	imul r13r, rbx         # i * nj
	shl r13r, 3            # i * nj * 8
	add r13r, r14          # &tmp[i][0]

	mov r11r, 0            # j = 0
.Lj_loop1:
	cmp r11r, rbx
	jge .Lnext_i1

	# For each j, compute sum over k
	movq xmm3, 0           # sum = 0
	mov r12r, 0            # k = 0
	mov r13r, r11r         # save j

.Lk_loop1:
	cmp r12r, r12
	jge .Lk_done1

	# A[i][k] = A[i][0] + k*8
	mov r14r, r12r
	shl r14r, 3            # k * 8
	movsd xmm4, [r12r+r14r]  # A[i][k] (r12r is &A[i][0])

	# B[k][j] = B + (k*nj + j)*8
	mov r13r, r12r
	imul r13r, rbx         # k * nj
	add r13r, r11r         # + j
	shl r13r, 3            # * 8
	movsd xmm5, [r8+r13r]  # B[k][j]

	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	inc r12r
	jmp .Lk_loop1

.Lk_done1:
	mulsd xmm3, xmm0       # multiply by alpha

	# Store tmp[i][j]
	mov r13r, r11
	imul r13r, rbx         # i * nj
	add r13r, r11r         # + j
	shl r13r, 3            # * 8
	movsd [r14+r13r], xmm3

	inc r11r
	jmp .Lj_loop1

.Lnext_i1:
	inc r11
	jmp .Li_loop1

.Lstep1_done:
	# Step 2: D = beta * D + tmp * C
	# D[i][l] = beta * D[i][l] + sum_{j} tmp[i][j] * C[j][l]

	mov r11, 0             # i = 0
.Li_loop2:
	cmp r11, rax
	jge .Lstep2_done

	mov r11r, 0            # l = 0
.Ll_loop2:
	cmp r11r, r13
	jge .Lnext_i2

	movq xmm3, 0           # sum = 0
	mov r12r, 0            # j = 0
.Lj_loop2:
	cmp r12r, rbx
	jge .Lj_done2

	# tmp[i][j] = tmp + (i*nj + j)*8
	mov r13r, r11
	imul r13r, rbx         # i * nj
	add r13r, r12r         # + j
	shl r13r, 3            # * 8
	movsd xmm4, [r14+r13r]

	# C[j][l] = C + (j*nl + l)*8
	mov r13r, r12r
	imul r13r, r13         # j * nl
	add r13r, r11r         # + l
	shl r13r, 3            # * 8
	movsd xmm5, [r9+r13r]

	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	inc r12r
	jmp .Lj_loop2

.Lj_done2:
	# D[i][l] = beta * D[i][l] + sum
	mov r13r, r11
	imul r13r, r13         # i * nl
	add r13r, r11r         # + l
	shl r13r, 3            # * 8
	movsd xmm6, [r10+r13r]  # D[i][l]
	mulsd xmm6, xmm1        # beta * D[i][l]
	addsd xmm3, xmm6
	movsd [r10+r13r], xmm3  # store back

	inc r11r
	jmp .Ll_loop2

.Lnext_i2:
	inc r11
	jmp .Li_loop2

.Lstep2_done:
	# Restore xmm6, xmm7
	movapd xmm6, [rsp+8]
	movapd xmm7, [rsp+0]
	leave
	ret

	.size mm2, .-mm2
