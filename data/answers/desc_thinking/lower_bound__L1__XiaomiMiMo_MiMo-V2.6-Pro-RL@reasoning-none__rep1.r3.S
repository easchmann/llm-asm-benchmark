    .text
    .globl lower_bound
    .p2align 4, 0x90
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %rax
    movq    %rsi, %r13
    movq    %rdx, %r11
    movq    %rcx, %r12
    movq    %r8,  %r14

    xorq    %r8,  %r8

.Lquery_loop:
    cmpq    %r11, %r8
    jge     .Ldone

    movq    (%r12,%r8,8), %rdx

    xorq    %rbx, %rbx
    movq    %rax, %r9

.Lbin_search:
    cmpq    %r9, %rbx
    jge     .Lsearch_done

    movq    %rbx, %r10
    addq    %r9,  %r10
    shrq    %r10

    movq    (%r13,%r10,8), %rcx
    cmpq    %rdx, %rcx
    jge     .Lgo_hi

    leaq    1(%r10), %rbx
    jmp     .Lbin_search

.Lgo_hi:
    movq    %r10, %r9
    jmp     .Lbin_search

.Lsearch_done:
    movq    %rbx, (%r14,%r8,8)
    incq    %r8
    jmp     .Lquery_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
