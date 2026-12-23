    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rcx=C, r8=A

syrk:
    .cfi_startproc

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %rbp          # rbp = m

    movq    %rcx, %r12          # r12 = C
    movq    %r8,  %r13          # r13 = A

    movsd   %xmm0, %xmm12       # xmm12 = alpha
    movsd   %xmm1, %xmm13       # xmm13 = beta

    leaq    (,%rbx,8), %r14     # r14 = 8*n  (C row stride in bytes)
    leaq    (,%rbp,8), %r15     # r15 = 8*m  (A row stride in bytes)

    xorq    %r9, %r9            # r9 = i = 0

i_loop:
    cmpq    %rbx, %r9
    jge     .done

    # ---- Phase 1: C[i, 0..i] *= beta ----
    imulq   %r14, %r9, %rdi     # rdi = i * 8*n
    addq    %r12, %rdi          # rdi = &C[i, 0]

    xorq    %rcx, %rcx          # rcx = j = 0

p1_loop:
    cmpq    %r9, %rcx
    jg      .p1_done

    movsd   (%rdi), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rdi
    incq    %rcx
    jmp     p1_loop

.p1_done:

    # ---- Phase 2 ----
    xorq    %r10, %r10          # r10 = k = 0

k_loop:
    cmpq    %rbp, %r10
    jge     .i_next

    # rsi = &A[i, k]
    imulq   %r15, %r9, %rsi     # rsi = i * 8*m
    addq    %r13, %rsi          # rsi = &A[i, 0]
    leaq    (%rsi,%r10,8), %rsi # rsi = &A[i, k]

    # xmm14 = alpha * A[i, k]
    movsd   (%rsi), %xmm14
    mulsd   %xmm12, %xmm14

    # rdi = &C[i, i]
    imulq   %r14, %r9, %rdi
    addq    %r12, %rdi
    leaq    (%rdi,%r9,8), %rdi  # rdi = &C[i, i]

    # j from i down to 0
    movq    %r9, %rcx           # rcx = j = i

j_loop:
    movsd   (%rsi), %xmm0       # xmm0 = A[j, k]
    mulsd   %xmm14, %xmm0
    addsd   (%rdi), %xmm0
    movsd   %xmm0, (%rdi)

    subq    $8, %rdi
    subq    %r15, %rsi

    decq    %rcx
    jns     j_loop

    incq    %r10
    jmp     k_loop

.i_next:
    incq    %r9
    jmp     i_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .cfi_endproc
