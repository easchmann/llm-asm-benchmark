	.text
	.globl mvt
	.type mvt, @function
mvt:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	movq  %rdi, %r12   # r12 = n
	movq  %rsi, %r13   # r13 = x1
	movq  %rdx, %r14   # r14 = x2
	movq  %rcx, %r15   # r15 = y_1
	movq  %r8,  %rbx   # rbx = y_2
	movq  %r9,  %r11   # r11 = A

	cmpq $0, %r12
	jle  .Ldone

	# r10 = 8*n (row stride in bytes)
	leaq (%r12, %r12, 7), %r10
	shlq $1, %r10

	# ---- Part 1: x1[i] += dot(A_row_i, y1) ----
	movq  %r12, %rcx     # outer counter i
	cmpq $0, %rcx
	jle  .Lp1_done

.Lp1_outer:
	movq  %rcx, %r9
	imulq %r10, %r9
	leaq  (%r11, %r9), %r9    # r9 = &A[i][0]

	leaq  (%r13, %rcx, 3), %rax
	shlq  $1, %rax
	leaq  (%r13, %rax), %rax  # rax = &x1[i]

	leaq  (%r15, $0), %r10    # r10 = y1 ptr
	movq  %r12, %rdx          # rdx = n
	vzeroall

.Lp1_vec:
	cmpq $4, %rdx
	jl   .Lp1_tail
	vmovupd (%r9),  %ymm1
	vmovupd (%r10), %ymm2
	vmulpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm1, %ymm0, %ymm0
	addq $32, %r9
	addq $32, %r10
	subq $4, %rdx
	jmp  .Lp1_vec

.Lp1_tail:
	cmpq $0, %rdx
	jle  .Lp1_hsum
.Lp1_scalar:
	movsd (%r10), %xmm3
	mulsd (%r9),  %xmm3
	addsd %xmm3, %xmm0
	addq  $8, %r9
	addq  $8, %r10
	decq  %rdx
	jne   .Lp1_scalar

.Lp1_hsum:
	vextractf64 $0, %ymm0, %xmm1
	vextractf64 $1, %ymm0, %xmm2
	vextractf64 $2, %ymm0, %xmm3
	vextractf64 $3, %ymm0, %xmm4
	addsd %xmm1, %xmm2
	addsd %xmm3, %xmm2
	addsd %xmm4, %xmm2

	movsd (%rax), %xmm5
	addsd %xmm2, %xmm5
	movsd %xmm5, (%rax)

	decq %rcx
	jg   .Lp1_outer

.Lp1_done:

	# ---- Part 2: x2[i] += sum_j A[j][i]*y2[j] ----
	# Loop j outer, i inner
	movq  %r12, %rcx
	cmpq $0, %rcx
	jle  .Ldone

.Lp2_outer:
	movq  %rcx, %r9
	imulq %r10, %r9
	leaq  (%r11, %r9), %r9    # r9 = &A[j][0]

	# scale = y2[j]
	leaq  (%rbx, %rcx, 3), %r10
	shlq  $1, %r10
	movsd (%r10), %xmm0
	vbroadcastsd %xmm0, %ymm1

	leaq  (%r14, $0), %r10    # r10 = x2 ptr
	leaq  (%r9,   $0), %r15   # r15 = A row ptr (temp)
	movq  %r12, %rdx          # rdx = n

.Lp2_vec:
	cmpq $4, %rdx
	jl   .Lp2_tail
	vmovupd (%r15), %ymm2
	vmulpd  %ymm1, %ymm2, %ymm2
	vmovupd (%r10), %ymm3
	vaddpd  %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%r10)
	addq $32, %r15
	addq $32, %r10
	subq $4, %rdx
	jmp  .Lp2_vec

.Lp2_tail:
	cmpq $0, %rdx
	jle  .Lp2_next
.Lp2_scalar:
	movsd (%r15), %xmm2
	mulsd %xmm1, %xmm2
	movsd (%r10), %xmm3
	addsd %xmm2, %xmm3
	movsd %xmm3, (%r10)
	addq $8, %r15
	addq $8, %r10
	decq %rdx
	jne  .Lp2_scalar

.Lp2_next:
	decq %rcx
	jg   .Lp2_outer

.Ldone:
	popl %r11
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	ret
	.size mvt, .-mvt
