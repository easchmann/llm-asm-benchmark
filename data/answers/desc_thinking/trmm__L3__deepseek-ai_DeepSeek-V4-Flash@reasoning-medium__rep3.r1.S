    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $8, %rsp
    vmovsd  %xmm0, (%rsp)

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rcx, %r14          # A
    movq    %r8,  %r15          # B

    xorq    %rbx, %rbx          # i = 0
.Louter_i:
    cmpq    %r12, %rbx
    jge     .Ldone

    xorq    %rbp, %rbp          # j = 0
.Louter_j:
    cmpq    %r13, %rbp
    jge     .Lnext_i

    # acc = B[i][j]
    movq    %r13, %rax
    imulq   %rbx, %rax          # i*n
    addq    %rbp, %rax          # + j
    leaq    (%r15,%rax,8), %r8  # &B[i][j]
    movsd   (%r8), %xmm0        # acc

    # k = i+1
    leaq    1(%rbx), %r9
    jmp     .Lk_test
.Lk_loop:
    # A[k][i] = A + k*m + i
    movq    %r12, %rax
    imulq   %r9, %rax           # k*m
    addq    %rbx, %rax          # + i
    leaq    (%r14,%rax,8), %rax
    movsd   (%rax), %xmm1       # a

    # B[k][j] = B + k*n + j
    movq    %r13, %rax
    imulq   %r9, %rax           # k*n
    addq    %rbp, %rax          # + j
    leaq    (%r15,%rax,8), %rax
    movsd   (%rax), %xmm2       # b

    mulsd   %xmm1, %xmm2        # a*b
    addsd   %xmm2, %xmm0        # acc += a*b

    incq    %r9
.Lk_test:
    cmpq    %r12, %r9
    jl      .Lk_loop

    mulsd   (%rsp), %xmm0       # acc *= alpha
    movsd   %xmm0, (%r8)        # B[i][j] = acc

    incq    %rbp
    jmp     .Louter_j
.Lnext_i:
    incq    %rbx
    jmp     .Louter_i
.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
