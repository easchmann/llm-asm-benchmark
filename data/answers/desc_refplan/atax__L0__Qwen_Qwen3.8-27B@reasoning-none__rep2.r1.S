	.text
	.globl atax
	.type atax, @function
atax:
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	movq %rsi, %r11
	andq $-4, %r11

	# Clear y
	movq %r8, %r12              # r12 = y pointer
	vxorps %xmm0, %xmm0, %xmm0
	vmovaps %xmm0, %xmm1        # zero ymm1 lower half too? Actually use ymm
	# Zero out ymm0 for vector stores
	vxorps %ymm0, %ymm0, %ymm0
	movq $0, %r10
	cmpq %r11, %r10
	jge .y_clear_scalar
.y_clear_vec:
	vmovupd %ymm0, (%r12)
	addq $4, %r10
	addq $32, %r12
	cmpq %r11, %r10
	jl .y_clear_vec
.y_clear_scalar:
	cmpq %rsi, %r10
	jge .main_loop
.y_clear_scalar_loop:
	vmovsd %xmm0, (%r12)
	addq $1, %r10
	addq $8, %r12
	cmpq %rsi, %r10
	jl .y_clear_scalar_loop

.main_loop:
	# rdi = remaining rows
	cmpq $0, %rdi
	je .done_main
.row:
	# rdx = A + 8*n*i (current row start)
	# r9 = &tmp[i]
	# Compute dot product s = sum_j A[i][j]*x[j]
	movq %rdx, %r12             # r12 = A[i][0]
	movq %rcx, %r13             # r13 = x[0]

	vxorps %ymm0, %ymm0, %ymm0
	movq $0, %r10
	cmpq %r11, %r10
	jge .dot_scalar
.dot_vec:
	vmovupd %r12, %ymm1
	vmovupd %r13, %ymm2
	vmulpd %ymm1, %ymm2
	vaddpd %ymm2, %ymm0
	addq $4, %r10
	addq $32, %r12
	addq $32, %r13
	cmpq %r11, %r10
	jl .dot_vec

	# Sum 4 lanes -> scalar
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0
	vmovhlps %xmm0, %xmm0, %xmm1
	vaddsd %xmm1, %xmm0

.dot_scalar:
	cmpq %rsi, %r10
	jge .dot_done
.dot_scalar_loop:
	vmovsd %r12, %xmm1
	vmovsd %r13, %xmm2
	vmulsd %xmm2, %xmm1
	vaddsd %xmm1, %xmm0
	addq $1, %r10
	addq $8, %r12
	addq $8, %r13
	cmpq %rsi, %r10
	jl .dot_scalar_loop
.dot_done:

	# Store to tmp[i]
	vmovsd %xmm0, (%r9)
	addq $8, %r9

	# Update y[j] += A[i][j] * s
	movq %rdx, %r12             # A[i][0]
	movq %r8, %r13              # y[0]
	vbroadcastsd %xmm0, %ymm1  # broadcast s to all 4 lanes

	movq $0, %r10
	cmpq %r11, %r10
	jge .y_update_scalar
.y_update_vec:
	vmovupd %r12, %ymm2
	vmulpd %ymm1, %ymm2
	vmovupd %r13, %ymm3
	vaddpd %ymm2, %ymm3
	vmovupd %ymm3, %r13
	addq $4, %r10
	addq $32, %r12
	addq $32, %r13
	cmpq %r11, %r10
	jl .y_update_vec
.y_update_scalar:
	cmpq %rsi, %r10
	jge .row_end
.y_update_scalar_loop:
	vmovsd %r12, %xmm1
	vmulsd %xmm0, %xmm1
	vmovsd %r13, %xmm2
	vaddsd %xmm1, %xmm2
	vmovsd %xmm2, %r13
	addq $1, %r10
	addq $8, %r12
	addq $8, %r13
	cmpq %rsi, %r10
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
