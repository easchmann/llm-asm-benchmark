	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	/* Arguments after prologue (5 pushes = 40 bytes offset):
	   rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
	   y is at 40(%rsp) */

	movq %rdi, %r10        ; r10 = nrows
	movq %rcx, %r11        ; r11 = col
	movq %r8, %r12         ; r12 = val
	movq %r9, %r13         ; r13 = x
	movq %rdx, %r14        ; r14 = rowptr
	movq 40(%rsp), %rbx    ; rbx = y

	xorl %esi, %esi        ; esi = i = 0

.Louter_loop:
	cmpl %esi, %r10d
	je .Lend_outer

	; start = rowptr[i], end = rowptr[i+1]
	movq (%r14, %rsi, 8), %rdx       ; rdx = start
	movq 8(%r14, %rsi, 8), %rcx      ; rcx = end

	; Initialize accumulator to 0.0
	movsd $0.0, %xmm0

	; If start == end, skip inner loop
	cmpq %rdx, %rcx
	je .Lstore_y

	; Inner loop: j from start to end-1
	movq %rdx, %r8         ; r8 = j

.Linner_loop:
	cmpq %rcx, %r8
	jge .Lstore_y

	; Load col[j]
	movq (%r11, %r8, 8), %r9        ; r9 = col[j]

	; Load x[col[j]]
	leaq (%r13, %r9, 8), %r9        ; r9 = &x[col[j]]
	movsd (%r9), %xmm1              ; xmm1 = x[col[j]]

	; Load val[j]
	movsd (%r12, %r8, 8), %xmm2     ; xmm2 = val[j]

	; FMA: xmm0 = xmm0 + xmm1 * xmm2
	vfmadd231sd %xmm1, %xmm2, %xmm0

	incq %r8
	jmp .Linner_loop

.Lstore_y:
	; Store y[i] = xmm0
	movsd %xmm0, (%rbx, %rsi, 8)

	incl %esi
	jmp .Louter_loop

.Lend_outer:
	popl %rbp
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	ret

	.size spmv, .-spmv
