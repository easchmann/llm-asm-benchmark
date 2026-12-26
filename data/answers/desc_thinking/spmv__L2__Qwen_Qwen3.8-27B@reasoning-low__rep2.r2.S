    .code64
    .globl spmv
    .text
    .type spmv, @function

spmv:
    # System V AMD64 ABI:
    # %rdi     = nrows
    # %rsi     = ncols
    # %rdx     = rowptr
    # %rcx     = col
    # %r8      = val
    # %r9      = x
    # [rsp+8]  = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    16(%rbp), %r10       # r10 = y (7th stack arg, at rbp+16)

    movq    %rdi, %rbx           # rbx = nrows
    movq    %rdx, %r12           # r12 = rowptr
    movq    %rcx, %r13           # r13 = col
    movq    %r8,  %r14           # r14 = val
    movq    %r9,  %r15           # r15 = x

    xorl    %r11d, %r11d         # i = 0

.row_loop:
    cmpq    %rbx, %r11
    jge     .done

    # Load row boundaries
    movq    (%r12, %r11, 8), %rax       # rax = rowptr[i]
    movq    8(%r12, %r11, 8), %rcx      # rcx = rowptr[i+1]

    xorps   %xmm0, %xmm0               # sum = 0.0

    # Skip inner loop if row is empty
    cmpq    %rax, %rcx
    je      .store_y

    movq    %rax, %rsi                 # j = rowptr[i]

.inner_loop:
    cmpq    %rcx, %rsi
    jge     .store_y
    movq    (%r13, %rsi, 8), %rdx       # rdx = col[j]
    movsd   0(%r15, %rdx, 8), %xmm1     # xmm1 = x[col[j]]
    mulsd   0(%r14, %rsi, 8), %xmm1     # xmm1 = val[j] * x[col[j]]
    addsd   %xmm1, %xmm0               # sum += val[j] * x[col[j]]
    incq    %rsi
    jmp     .inner_loop

.store_y:
    movsd   %xmm0, 0(%r10, %r11, 8)    # y[i] = sum

    incq    %r11
    jmp     .row_loop

.done:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
