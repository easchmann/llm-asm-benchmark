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

	mov rbp, rsp
	sub rsp, 32

	# Save xmm4-xmm7
	movaps [rsp+24], xmm7
	movaps [rsp+16], xmm6
	movaps [rsp+8], xmm5
	movaps [rsp+0], xmm4

	# Load arguments
	# rbp+16: rcx (nl)
	# rbp+24: rdx (nk)
	# rbp+32: rsi (nj)
	# rbp+40: rdi (ni)
	# rbp+48: r11
	# rbp+56: r10
	# rbp+64: r9 (A)
	# rbp+72: r8 (tmp)
	# rbp+80: r15
	# rbp+88: r14
	# rbp+96: r13
	# rbp+104: r12
	# rbp+112: rbx
	# rbp+120: rbp
	# rbp+128: return address
	# rbp+136: B
	# rbp+144: C
	# rbp+152: D

	mov rax, [rbp+40]       # rax = ni
	mov rcx, [rbp+32]       # rcx = nj
	mov rdx, [rbp+24]       # rdx = nk
	mov rsi, [rbp+16]       # rsi = nl
	mov rdi, [rbp+72]       # rdi = tmp
	mov r8, [rbp+64]        # r8 = A
	mov r9, [rbp+136]       # r9 = B
	mov r10, [rbp+144]      # r10 = C
	mov r11, [rbp+152]      # r11 = D
	# xmm0 = alpha, xmm1 = beta

	# Step 1: tmp = alpha * (A * B)
	# tmp[i][j] = alpha * sum_{k} A[i][k] * B[k][j]

	mov r12, 0             # i = 0
.Li_loop1:
	cmp r12, rax
	jge .Lstep1_done

	# Compute base for row i in A: &A[i][0] = A + i*nk*8
	mov r13, r12
	imul r13, rdx         # i * nk
	shl r13, 3            # i * nk * 8
	add r13, r8           # r13 = &A[i][0]

	# Compute base for row i in tmp: &tmp[i][0] = tmp + i*nj*8
	mov r14, r12
	imul r14, rcx         # i * nj
	shl r14, 3            # i * nj * 8
	add r14, rdi          # r14 = &tmp[i][0]

	mov r15, 0            # j = 0
.Lj_loop1:
	cmp r15, rcx
	jge .Lnext_i1

	# For each j, compute sum over k
	movq xmm2, 0           # sum = 0
	mov r13r, 0            # k = 0

.Lk_loop1:
	cmp r13r, rdx
	jge .Lk_done1

	# A[i][k] = r13 + k*8
	mov r14r, r13r
	shl r14r, 3            # k * 8
	movsd xmm3, [r13+r14r]  # A[i][k]

	# B[k][j] = B + (k*nj + j)*8
	mov r14r, r13r
	imul r14r, rcx         # k * nj
	add r14r, r15          # + j
	shl r14r, 3            # * 8
	movsd xmm4, [r9+r14r]  # B[k][j]

	mulsd xmm3, xmm4
	addsd xmm2, xmm3

	inc r13r
	jmp .Lk_loop1

.Lk_done1:
	mulsd xmm2, xmm0       # multiply by alpha

	# Store tmp[i][j]
	# tmp[i][j] = r14 + j*8
	mov r13r, r15
	shl r13r, 3            # j * 8
	movsd [r14+r13r], xmm2

	inc r15
	jmp .Lj_loop1

.Lnext_i1:
	inc r12
	jmp .Li_loop1

.Lstep1_done:
	# Step 2: D = beta * D + tmp * C
	# D[i][l] = beta * D[i][l] + sum_{j} tmp[i][j] * C[j][l]

	mov r12, 0             # i = 0
.Li_loop2:
	cmp r12, rax
	jge .Lstep2_done

	mov r15, 0            # l = 0
.Ll_loop2:
	cmp r15, rsi
	jge .Lnext_i2

	movq xmm2, 0           # sum = 0
	mov r13, 0             # j = 0
.Lj_loop2:
	cmp r13, rcx
	jge .Lj_done2

	# tmp[i][j] = tmp + (i*nj + j)*8
	mov r14, r12
	imul r14, rcx         # i * nj
	add r14, r13          # + j
	shl r14, 3            # * 8
	movsd xmm3, [rdi+r14]

	# C[j][l] = C + (j*nl + l)*8
	mov r14r, r13
	imul r14r, rsi         # j * nl
	add r14r, r15          # + l
	shl r14r, 3            # * 8
	movsd xmm4, [r10+r14r]

	mulsd xmm3, xmm4
	addsd xmm2, xmm3

	inc r13
	jmp .Lj_loop2

.Lj_done2:
	# D[i][l] = beta * D[i][l] + sum
	# D[i][l] = D + (i*nl + l)*8
	mov r14, r12
	imul r14, rsi         # i * nl
	add r14, r15          # + l
	shl r14, 3            # * 8
	movsd xmm5, [r11+r14]  # D[i][l]
	mulsd xmm5, xmm1        # beta * D[i][l]
	addsd xmm2, xmm5
	movsd [r11+r14], xmm2  # store back

	inc r15
	jmp .Ll_loop2

.Lnext_i2:
	inc r12
	jmp .Li_loop2

.Lstep2_done:
	# Restore xmm4-xmm7
	movapd xmm4, [rsp+0]
	movapd xmm5, [rsp+8]
	movapd xmm6, [rsp+16]
	movapd xmm7, [rsp+24]
	leave
	ret

	.size mm2, .-mm2
