	.text
	.globl atax
	.type atax, @function
atax:
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	mov r11, rsi
	and r11, -4

	# Clear y
	mov r12, r8              # r12 = y pointer
	vxorps ymm0, ymm0, ymm0
	mov r10, $0
	cmp r10, r11
	jge .y_clear_scalar
.y_clear_vec:
	vmovupd (r12), ymm0
	add r10, $4
	add r12, $32
	cmp r10, r11
	jl .y_clear_vec
.y_clear_scalar:
	cmp r10, rsi
	jge .main_loop
.y_clear_scalar_loop:
	vmovsd (r12), ymm0
	add r10, $1
	add r12, $8
	cmp r10, rsi
	jl .y_clear_scalar_loop

.main_loop:
	# rdi = remaining rows
	cmp rdi, $0
	jge .done_main
	# Wait, rdi starts at m. Loop while rdi > 0.
	cmp rdi, $0
	je .done_main
.row:
	# rdx = A + 8*n*i (current row start)
	# r9 = &tmp[i]
	# Compute dot product s = sum_j A[i][j]*x[j]
	# Save row start for later use
	mov r12, rdx             # r12 = A[i][0]
	mov r13, rcx             # r13 = x[0]

	vxorps ymm0, ymm0, ymm0
	mov r10, $0
	cmp r10, r11
	jge .dot_scalar
.dot_vec:
	vmovupd ymm1, (r12)
	vmovupd ymm2, (r13)
	vmulpd ymm2, ymm2, ymm1
	vaddpd ymm0, ymm0, ymm2
	add r10, $4
	add r12, $32
	add r13, $32
	cmp r10, r11
	jl .dot_vec

	# Sum 4 lanes -> scalar
	vextractf128 xmm1, ymm0, 1
	vaddpd xmm0, xmm0, xmm1
	vmovhlps xmm1, xmm0, xmm0
	vaddsd xmm0, xmm0, xmm1

.dot_scalar:
	cmp r10, rsi
	jge .dot_done
.dot_scalar_loop:
	vmovsd xmm1, (r12)
	vmovsd xmm2, (r13)
	vmulsd xmm1, xmm1, xmm2
	vaddsd xmm0, xmm0, xmm1
	add r10, $1
	add r12, $8
	add r13, $8
	cmp r10, rsi
	jl .dot_scalar_loop
.dot_done:

	# Store to tmp[i]
	vmovsd (r9), xmm0
	add r9, $8

	# Update y[j] += A[i][j] * s
	# Reset r12 to row start, r13 to y start (r8)
	mov r12, rdx             # A[i][0]
	mov r13, r8              # y[0]
	# Load s from tmp[i-1]... actually we just stored it. Use the value.
	# Broadcast s to ymm
	vmovsd ymm1, (r9)        # load s (r9 was advanced, so r9-8 = tmp[i])
	# Wait: r9 was incremented after store. So tmp[i] is at r9-8.
	# Better: use xmm0 which still has s.
	vbroadcastsd ymm1, xmm0  # broadcast s to all 4 lanes

	mov r10, $0
	cmp r10, r11
	jge .y_update_scalar
.y_update_vec:
	vmovupd ymm2, (r12)      # A[i][j..j+3]
	vmulpd ymm2, ymm2, ymm1  # A[i][j..j+3] * s
	vmovupd ymm3, (r13)      # y[j..j+3]
	vaddpd ymm3, ymm3, ymm2  # y + A*s
	vmovupd (r13), ymm3      # store back
	add r10, $4
	add r12, $32
	add r13, $32
	cmp r10, r11
	jl .y_update_vec
.y_update_scalar:
	cmp r10, rsi
	jge .row_end
.y_update_scalar_loop:
	vmovsd xmm1, (r12)
	vmulsd xmm1, xmm1, xmm0
	vmovsd xmm2, (r13)
	vaddsd xmm2, xmm2, xmm1
	vmovsd (r13), xmm2
	add r10, $1
	add r12, $8
	add r13, $8
	cmp r10, rsi
	jl .y_update_scalar_loop
.row_end:

	# Advance to next row
	lea rdx, [rdx + r11*8]   # rdx += 8*n  (8*n = 8*(n & -4 + n%4)... wait)
	# 8*n bytes. We have n in original... we overwrote? No, rsi is still n.
	# r11 = n & -4, so 8*n = 8*r11 + 8*(n - r11) = 8*r11 + 8*(r11 & 3)
	# Simpler: just compute 8*n
	mov r12, rsi
	shl r12, $3              # r12 = 8*n
	add rdx, r12

	dec rdi
	jg .row

.done_main:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack, "", @progbits
