    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r12        # r12 = n
    mov     %rsi, %r13        # r13 = A
    xor     %r14, %r14        # j = 0

.Louter:
    cmp     %r12, %r14
    jge     .Ldone_zero

    # rowJ = A + j*n   (pointer, element index base)
    mov     %r14, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rbp   # rbp = &A[j*n]

    # d = A[j*n+j]
    movsd   (%rbp,%r14,8), %xmm0

    xor     %rbx, %rbx
.Lk1:
    cmp     %r14, %rbx
    jge     .Lk1_done
    movsd   (%rbp,%rbx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rbx
    jmp     .Lk1
.Lk1_done:

    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rbp,%r14,8)
    movapd  %xmm0, %xmm2          # keep d for division

    lea     1(%r14), %r15         # i = j+1
.Lirow:
    cmp     %r12, %r15
    jge     .Lidone

    mov     %r15, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rcx   # rowI = &A[i*n]

    movsd   (%rcx,%r14,8), %xmm0  # s = A[i*n+j]

    xor     %rbx, %rbx
.Lk2:
    cmp     %r14, %rbx
    jge     .Lk2_done
    movsd   (%rcx,%rbx,8), %xmm1
    movsd   (%rbp,%rbx,8), %xmm3
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rbx
    jmp     .Lk2
.Lk2_done:
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%r14,8)

    inc     %r15
    jmp     .Lirow
.Lidone:

    inc     %r14
    jmp     .Louter

.Lfail:
    lea     1(%r14), %rax
    jmp     .Lret

.Ldone_zero:
    xor     %rax, %rax
    jmp     .Lret

.Lret:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky
