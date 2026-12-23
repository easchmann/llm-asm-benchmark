	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq  48(%rsp), %rbx       # y
	movq  %rdx, %r12           # rowptr
	movq  %rcx, %r13           # col
	movq  %r8, %r14            # val
	movq  %r9, %r15            # x
	xorl  %eax, %eax           # i = 0

.Louter:
	cmpq  %rdi, %rax
	jge   .Ldone
	movq  (%r12,%rax,8), %rcx        # j = rowptr[i]
	movq  8(%r12,%rax,8), %rdx       # end = rowptr[i+1]
	vpxor %ymm0, %ymm0, %ymm0        # acc = 0

	# Process 4 nonzeros at a time using AVX2 gather
.Linner4:
	movq  %rdx, %r11
	subq  %rcx, %r11
	cmpq  $4, %r11
	jl    .Ltail
	vmovdqu (%r13,%rcx,8), %ymm1     # load 4 column indices
	vpsllq $3, %ymm1, %ymm1          # convert to byte offsets
	vgatherqpd (%r15,%ymm1), %ymm2   # gather x[col[j]] values
	vmovdqu (%r14,%rcx,8), %ymm3     # load 4 val[j] entries
	vmulpd  %ymm3, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm0, %ymm0
	addq  $4, %rcx
	jmp   .Linner4

	# Handle remaining 1-3 nonzeros
.Ltail:
	cmpq  %rdx, %rcx
	jge   .Lreduce
	movq  (%r13,%rcx,8), %r11
	movsd (%r15,%r11,8), %xmm1
	movsd (%r14,%rcx,8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incl  %rcx
	jmp   .Ltail

	# Reduce 4-lane YMM accumulator to scalar
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd  %xmm1, %xmm0, %xmm0
	movhlps %xmm0, %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)

	incl  %rax
	jmp   .Louter

.Ldone:
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	ret
	.size spmv, .-spmv
