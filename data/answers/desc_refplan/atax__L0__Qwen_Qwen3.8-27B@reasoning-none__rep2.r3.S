	.text
	.globl atax
	.type atax, @function
atax:
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	movq %rsi, %r11
	andq $-4, %r11

	# Clear y
	movq %r8, %r10              # r10 = y pointer (using caller-saved register)
	vxorps %ymm0, %ymm0, %ymm0
	movq $0, %r13
	cmpq %r11, %r13
	jge .y_clear_scalar
.y_clear_vec:
	vmovupd %ymm0, (%r10)
	addq $4, %r13
	addq $32, %r10
	cmpq %r11, %r13
	jl .y_clear_vec
.y_clear_scalar:
	cmpq %rsi, %r13
	jge .main_loop
.y_clear_scalar_loop:
	vmovsd %xmm0, (%r10)
	addq $1, %r13
	addq $8, %r10
	cmpq %rsi, %r13
	jl .y_clear_scalar_loop

.main_loop:
	# rdi = remaining rows
	cmpq $0, %rdi
	je .done_main
.row:
	# rdx = A + 8*n*i (current row start)
	# r9 = &tmp[i]
	# Compute dot product s = sum_j A[i][j]*x[j]
	movq %rdx, %r10             # r10 = A[i][0]
	movq %rcx, %r12             # r12 = x[0] (caller-saved, OK)

	vxorps %ymm0, %ymm0, %ymm0
	movq $0, %r13
	cmpq %r11, %r13
	jge .dot_scalar
.dot_vec:
	vmovupd (%r10), %ymm1
	vmovupd (%r12), %ymm2
	vmulpd %ymm1, %ymm2, %ymm3
	vaddpd %ymm3, %ymm0, %ymm0
	addq $4, %r13
	addq $32, %r10
	addq $32, %r12
	cmpq %r11, %r13
	jl .dot_vec

	# Sum 4 lanes -> scalar
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm0, %xmm1, %xmm0
	vmovhlps %xmm0, %xmm0, %xmm1
	vaddsd %xmm0, %xmm1, %xmm0

.dot_scalar:
	cmpq %rsi, %r13
	jge .dot_done
.dot_scalar_loop:
	vmovsd (%r10), %xmm1
	vmovsd (%r12), %xmm2
	vmulsd %xmm1, %xmm2, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0
	addq $1, %r13
	addq $8, %r10
	addq $8, %r12
	cmpq %rsi, %r13
	jl .dot_scalar_loop
.dot_done:

	# Store to tmp[i]
	vmovsd %xmm0, (%r9)
	addq $8, %r9

	# Update y[j] += A[i][j] * s
	movq %rdx, %r10             # A[i][0]
	movq %r8, %r12              # y[0] (caller-saved, OK)
	vbroadcastsd %xmm0, %ymm1  # broadcast s to all 4 lanes

	movq $0, %r13
	cmpq %r11, %r13
	jge .y_update_scalar
.y_update_vec:
	vmovupd (%r10), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd (%r12), %ymm3
	vaddpd %ymm3, %ymm2, %ymm3
	vmovupd %ymm3, (%r12)
	addq $4, %r13
	addq $32, %r10
	addq $32, %r12
	cmpq %r11, %r13
	jl .y_update_vec
.y_update_scalar:
	cmpq %rsi, %r13
	jge .row_end
.y_update_scalar_loop:
	vmovsd (%r10), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd (%r12), %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd %xmm1, (%r12)
	addq $1, %r13
	addq $8, %r10
	addq $8, %r12
	cmpq %rsi, %r13
	jl .y_update_scalar_loop
.row_end:

	# Advance to next row
	movq %rsi, %r12
	shlq $3, %r12               # r12 = 8*n
	addq %r12, %rdx

	decq %rdi
	jg .row

.done_main:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack, "", @progbits
