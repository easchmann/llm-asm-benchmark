.text
.globl spmv
.type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16

    movq    %rdi, %r10        # nrows
    movq    %rdx, %r12        # rowptr
    movq    %rcx, %r13        # col
    movq    %r8,  %r14        # val
    movq    %r9,  %r15        # x
    movq    56(%rsp), %r16   # y

    xorq    %rax, %rax       # i = 0

.row_loop:
    cmpq    %r10, %rax
    jge     .done

    movq    (%r12, %rax, 8), %rcx     # start = rowptr[i]
    movq    8(%r12, %rax, 8), %rdx    # end   = rowptr[i+1]

    vxorpd  %xmm0, %xmm0, %xmm0

    .inner_loop:
        cmpq    %rdx, %rcx
        jge     .store_row

        movq    (%r13, %rcx, 8), %r11
        movsd   (%r15, %r11, 8), %xmm1
        movsd   (%r14, %rcx, 8), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0

        addq    $1, %rcx
        jmp     .inner_loop

    .store_row:
        movsd   %xmm0, (%r16, %rax, 8)

        addq    $1, %rax
        jmp     .row_loop

    .done:
        vzeroupper
        popq    %r16
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

.size spmv, .-spmv
