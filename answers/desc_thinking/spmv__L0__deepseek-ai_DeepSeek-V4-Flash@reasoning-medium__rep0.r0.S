    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments that are callee-saved
    movq    %rdi, %rbx          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8,  %r15          # val
    movq    %r9,  %r12          # x
    movq    16(%rbp), %rdi      # y

    xorq    %rcx, %rcx          # i = 0

outer:
    cmpq    %rbx, %rcx
    jge     done

    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r13,%rcx,8), %rax
    leaq    1(%rcx), %rdx
    movq    (%r13,%rdx,8), %rdx

    movq    %rax, %rsi          # k = start
    pxor    %xmm0, %xmm0        # s = 0.0

inner:
    cmpq    %rdx, %rsi
    jge     inner_done

    # load col[k]
    movq    (%r14,%rsi,8), %rax
    # load x[col[k]] and val[k]
    movsd   (%r12,%rax,8), %xmm1
    movsd   (%r15,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     inner

inner_done:
    movsd   %xmm0, (%rdi,%rcx,8) # y[i] = s
    incq    %rcx
    jmp     outer

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spmv, .-spmv
