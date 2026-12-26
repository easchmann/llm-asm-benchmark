/* syrk.S - C = beta*C + alpha*A*A^T, lower triangle (j <= i) only.
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 */

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n
    mov     %rsi, %r12              # r12 = m
    mov     %rdx, %r13              # r13 = C
    mov     %rcx, %r14              # r14 = A
    xor     %r15, %r15              # r15 = i

.Li:
    cmp     %rbx, %r15              # if i >= n: done
    jge     .Ldone

    # rbp = &A[i][0] = A + i*m
    mov     %r15, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %rbp

    # r11 = &C[i][0] = C + i*n
    mov     %r15, %rax
    imul    %rbx, %rax
    lea     (%r13,%rax,8), %r11

    xor     %r10, %r10              # r10 = j = 0

.Lj:
    cmp     %r15, %r10              # if j > i: next row
    jg      .Lnexti

    # rdx = &A[j][0] = A + j*m
    mov     %r10, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %rdx

    xorpd   %xmm2, %xmm2            # xmm2 = packed accumulator
    xor     %rcx, %rcx              # rcx = k = 0
    mov     %r12, %rdi
    and     $-2, %rdi               # rdi = m rounded down to even

.Lkv:                                # vector loop, 2 doubles per step
    cmp     %rdi, %rcx
    jge     .Lkvdone
    movupd  (%rbp,%rcx,8), %xmm3
    movupd  (%rdx,%rcx,8), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
    add     $2, %rcx
    jmp     .Lkv

.Lkvdone:                            # horizontal sum into low lane of xmm2
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2

.Lkt:                                # scalar tail
    cmp     %r12, %rcx
    jge     .Lkdone
    movsd   (%rbp,%rcx,8), %xmm3
    mulsd   (%rdx,%rcx,8), %xmm3
    addsd   %xmm3, %xmm2
    inc     %rcx
    jmp     .Lkt

.Lkdone:
    mulsd   %xmm0, %xmm2            # xmm2 = alpha * dot
    movsd   (%r11,%r10,8), %xmm3    # xmm3 = C[i][j]
    mulsd   %xmm1, %xmm3            # xmm3 = beta * C[i][j]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11,%r10,8)

    inc     %r10
    jmp     .Lj

.Lnexti:
    inc     %r15
    jmp     .Li

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
