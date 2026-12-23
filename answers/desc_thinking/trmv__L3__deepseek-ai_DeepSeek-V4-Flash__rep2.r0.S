    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15          # n
    movq    %rsi, %r12          # L
    movq    %rdx, %r13          # x
    movq    %rcx, %r14          # y

    xorl    %ebx, %ebx          # i = 0
.Lrow_loop:
    cmpq    %r15, %rbx
    jge     .Ldone

    # zero accumulate vector y[i] (double scalar)
    xorpd   %xmm0, %xmm0        # acc = 0.0

    xorl    %eax, %eax          # j = 0
.Lcol_loop:
    cmpq    %rbx, %rax
    jg      .Lrow_done          # if j > i done for this row

    # compute L[i*n + j]
    movq    %rbx, %rcx
    imulq   %r15, %rcx          # i*n
    addq    %rax, %rcx          # i*n + j
    leaq    (%r12,%rcx,8), %rsi # &L[i*n+j]
    movsd   (%rsi), %xmm1       # L[i][j]

    # compute x[j]
    leaq    (%r13,%rax,8), %rdi # &x[j]
    mulsd   (%rdi), %xmm1       # L[i][j] * x[j]
    addsd   %xmm1, %xmm0        # acc += ...

    incq    %rax                # j++
    jmp     .Lcol_loop

.Lrow_done:
    # store y[i]
    leaq    (%r14,%rbx,8), %rsi
    movsd   %xmm0, (%rsi)

    incq    %rbx                # i++
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   trmv, .-trmv
