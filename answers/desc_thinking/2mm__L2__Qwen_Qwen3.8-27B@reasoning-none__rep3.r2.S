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
	movaps [rsp+8], xmm6
	movaps [rsp+0], xmm7

	mov rbp, rsp

	# Stack layout from rbp (after 14 pushes of 8 bytes = 112, plus sub rsp,16 = 128 total):
	# rbp+0  to rbp+15: xmm7
	# rbp+16 to rbp+31: xmm6
	# rbp+32: rcx (nl)
	# rbp+40: rdx (nk)
	# rbp+48: rsi (nj)
	# rbp+56: rdi (ni)
	# rbp+64: r11
	# rbp+72: r10
	# rbp+80: r9 (A)
	# rbp+88: r8 (tmp)
	# rbp+96: r15
	# rbp+104: r14
	# rbp+112: r13
	# rbp+120: r12
	# rbp+128: rbx
	# rbp+136: rbp
	# rbp+144: return address
	# rbp+152: B (from [orig_rsp+8])
	# rbp+160: C (from [orig_rsp+16])
	# rbp+168: D (from [orig_rsp+24])

	# Load arguments
	mov rax, [rbp+56]      # rax = ni
	mov rbx, [rbp+48]      # rbx = nj
	mov r12, [rbp+40]      # r12 = nk
	mov r13, [rbp+32]      # r13 = nl
	mov r14, [rbp+88]      # r14 = tmp
	mov r15, [rbp+80]      # r15 = A
	mov r8, [rbp+152]      # r8 = B
	mov r9, [rbp+160]      # r9 = C
	mov r10, [rbp+168]     # r10 = D
	# xmm0 = alpha, xmm1 = beta (still in registers)

	# Step 1: tmp = alpha * (A * B)
	# For i in 0..ni-1:
	#   For j in 0..nj-1:
	#     sum = 0
	#     For k in 0..nk-1:
	#       sum += A[i][k] * B[k][j]
	#     tmp[i][j] = alpha * sum

	mov r11, 0             # i = 0
.Li_loop1:
	cmp r11, rax
	jge .Lstep1_done

	# Compute base offsets for row i in A and tmp
	mov r12r, r11
	imul r12r, r12, 8      # i * nk * 8
	add r12r, r15          # &A[i][0]

	mov r13r, r11
	imul r13r, rbx, 8      # i * nj * 8
	add r13r, r14          # &tmp[i][0]

	mov r11r, 0            # j = 0
.Lj_loop1:
	cmp r11r, rbx
	jge .Lnext_i1

	# Compute B base for column j: B[k][j] = B + (k*nj + j)*8
	mov r12r, r11r
	shl r12r, 3            # j * 8

	mov r13r, r12r         # B offset for k=0: j*8
	movsd xmm2, [r8+r13r]  # Not needed, we'll compute in loop

	movq xmm3, 0           # sum = 0
	mov r12r, 0            # k = 0
	mov r13r, r11r         # Save j for inner loop
.Lk_loop1:
	cmp r12r, r12
	jge .Lk_done1

	# A[i][k] = A[i][0] + k*8
	mov r14r, r12r
	shl r14r, 3
	# Need to add to A[i][0] which is in... we lost it. Let me recompute.

	# Actually, let me restructure. I'll recompute indices each time for clarity.

	mov r13r, r11
	imul r13r, r12         # i * nk
	add r13r, r12r         # + k
	shl r13r, 3
	add r13r, r15
	movsd xmm4, [r13r]     # A[i][k]

	mov r13r, r12r
	imul r13r, rbx         # k * nj
	add r13r, r11r         # + j
	shl r13r, 3
	add r13r, r8
	movsd xmm5, [r13r]     # B[k][j]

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
	shl r13r, 3
	add r13r, r14
	movsd [r13r], xmm3

	inc r11r
	jmp .Lj_loop1

.Lnext_i1:
	inc r11
	jmp .Li_loop1

.Lstep1_done:
	# Step 2: D = beta * D + tmp * C
	# For i in 0..ni-1:
	#   For l in 0..nl-1:
	#     sum = 0
	#     For j in 0..nj-1:
	#       sum += tmp[i][j] * C[j][l]
	#     D[i][l] = beta * D[i][l] + sum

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
	imul r13r, rbx
	add r13r, r12r
	shl r13r, 3
	add r13r, r14
	movsd xmm4, [r13r]

	# C[j][l] = C + (j*nl + l)*8
	mov r13r, r12r
	imul r13r, r13
	add r13r, r11r
	shl r13r, 3
	add r13r, r9
	movsd xmm5, [r13r]

	mulsd xmm4, xmm5
	addsd xmm3, xmm4

	inc r12r
	jmp .Lj_loop2

.Lj_done2:
	# D[i][l] = beta * D[i][l] + sum
	mov r13r, r11
	imul r13r, r13         # i * nl
	add r13r, r11r         # + l
	shl r13r, 3
	add r13r, r10
	movsd xmm6, [r13r]     # D[i][l]
	mulsd xmm6, xmm1       # beta * D[i][l]
	addsd xmm3, xmm6
	movsd [r13r], xmm3     # store back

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
