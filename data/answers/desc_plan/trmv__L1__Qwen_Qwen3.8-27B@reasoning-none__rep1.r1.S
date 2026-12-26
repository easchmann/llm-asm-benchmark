	.globl trmv
	.type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # r12 = L base, r13 = x base, r14 = y base
    # rbx = row_stride, r15 = n (caller-saved, but we use it as local)
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %rdi, %r15

    # row_stride = n * 8
    movq    %r15, %rbx
    salq    $3, %rbx

    xorl    %eax, %eax      # i = 0
    movq    %r12, %r9       # r9 = L row pointer
    movq    %r14, %r10      # r10 = y pointer

    cmpq    $0, %r15
    je      .L_done

.L_outer_loop:
    movl    %eax, %ecx      # k = i + 1
    incl    %ecx

    movl    %ecx, %edx
    andl    $1, %edx        # tail
    shrq    $1, %rcx        # v_iter

    movq    %r9, %r11       # L inner pointer
    movq    %r13, %r8       # x inner pointer

    pxor    %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .L_skip_vector

.L_vec_loop:
    movupd  %xmm2, (%r11)
    movupd  %xmm3, (%r8)
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %r11
    addq    $16, %r8
    decq    %rcx
    jnz     .L_vec_loop

.L_skip_vector:
    testl   %edx, %edx
    jz      .L_finish_row

    movsd   %xmm2, (%r11)
    mulsd   (%r8), %xmm2
    addsd   %xmm2, %xmm0

.L_finish_row:
    movhlps %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    addq    $8, %r10
    addq    %rbx, %r9       # next L row
    incl    %eax

    cmpq    %r15, %rax
    jl      .L_outer_loop

.L_done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.size trmv, .-trmv
