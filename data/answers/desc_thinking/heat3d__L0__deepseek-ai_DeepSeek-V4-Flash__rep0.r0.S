    .text
    .globl heat3d

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r8 = n, r9 = A, r10 = B
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rcx, %r10

    # r11 = (n*n)
    movq    %r8, %rax
    imulq   %r8, %rax
    movq    %rax, %r11

    # offset for i*n*n + j*n + k => index = (i*n + j)*n + k
    # We'll do nested loops with indices:
    # r12 = t (outer loop tsteps)
    xorl    %r12d, %r12d

.Ltloop:
    cmpq    %rdi, %r12
    jge     .Lend

    # ---- first sweep: B from A ----
    # i from 1 to n-2
    movq    $1, %r13          # i
.Li1:
    leaq    -1(%r8), %rax
    subq    $1, %rax          # n-2
    cmpq    %rax, %r13
    jg      .Ldone1

    # j from 1 to n-2
    movq    $1, %r14          # j
.Lj1:
    leaq    -1(%r8), %rax
    subq    $1, %rax
    cmpq    %rax, %r14
    jg      .Lnexti1

    # k from 1 to n-2
    movq    $1, %r15          # k
.Lk1:
    leaq    -1(%r8), %rax
    subq    $1, %rax
    cmpq    %rax, %r15
    jg      .Lnextj1

    # compute offsets:
    # idx = (i*n + j)*n + k
    movq    %r13, %rax
    imulq   %r8, %rax        # i*n
    addq    %r14, %rax       # + j
    imulq   %r8, %rax        # * n
    addq    %r15, %rax       # + k
    movq    %rax, %rbx       # base index

    # load neighbors from A:
    # A[i+1][j][k]  => offset + n^2
    movq    %rbx, %rax
    addq    %r11, %rax
    movsd   (%r9,%rax,8), %xmm0   # a_p1

    # A[i-1][j][k]  => offset - n^2
    movq    %rbx, %rax
    subq    %r11, %rax
    movsd   (%r9,%rax,8), %xmm1   # a_m1

    # A[i][j+1][k]  => offset + n
    movq    %rbx, %rax
    addq    %r8, %rax
    movsd   (%r9,%rax,8), %xmm2   # a_jp1

    # A[i][j-1][k]  => offset - n
    movq    %rbx, %rax
    subq    %r8, %rax
    movsd   (%r9,%rax,8), %xmm3   # a_jm1

    # A[i][j][k+1]  => offset + 1
    movq    %rbx, %rax
    incq    %rax
    movsd   (%r9,%rax,8), %xmm4   # a_kp1

    # A[i][j][k-1]  => offset - 1
    movq    %rbx, %rax
    decq    %rax
    movsd   (%r9,%rax,8), %xmm5   # a_km1

    # A[i][j][k] center
    movsd   (%r9,%rbx,8), %xmm6   # center

    # compute: 0.125*(a_p1 - 2*center + a_m1)
    movsd   %xmm6, %xmm7
    addpd   %xmm7, %xmm7         # 2*center
    movapd  %xmm0, %xmm8
    subpd   %xmm7, %xmm8         # a_p1 - 2*c
    addpd   %xmm1, %xmm8         # + a_m1
    mulsd   .Lconst125(%rip), %xmm8

    # 0.125*(a_jp1 - 2*center + a_jm1)
    movapd  %xmm2, %xmm9
    subpd   %xmm7, %xmm9
    addpd   %xmm3, %xmm9
    mulsd   .Lconst125(%rip), %xmm9

    # 0.125*(a_kp1 - 2*center + a_km1)
    movapd  %xmm4, %xmm10
    subpd   %xmm7, %xmm10
    addpd   %xmm5, %xmm10
    mulsd   .Lconst125(%rip), %xmm10

    # sum all and add center
    addpd   %xmm8, %xmm9
    addpd   %xmm9, %xmm10
    addpd   %xmm6, %xmm10

    # store to B[idx]
    movsd   %xmm10, (%r10,%rbx,8)

    incq    %r15
    jmp     .Lk1

.Lnextj1:
    incq    %r14
    jmp     .Lj1

.Lnexti1:
    incq    %r13
    jmp     .Li1

.Ldone1:

    # ---- second sweep: A from B ----
    # i from 1 to n-2
    movq    $1, %r13
.Li2:
    leaq    -1(%r8), %rax
    subq    $1, %rax
    cmpq    %rax, %r13
    jg      .Ldone2

    movq    $1, %r14
.Lj2:
    leaq    -1(%r8), %rax
    subq    $1, %rax
    cmpq    %rax, %r14
    jg      .Lnexti2

    movq    $1, %r15
.Lk2:
    leaq    -1(%r8), %rax
    subq    $1, %rax
    cmpq    %rax, %r15
    jg      .Lnextj2

    # compute idx
    movq    %r13, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    imulq   %r8, %rax
    addq    %r15, %rax
    movq    %rax, %rbx

    # load B neighbors
    movq    %rbx, %rax
    addq    %r11, %rax
    movsd   (%r10,%rax,8), %xmm0   # b_p1

    movq    %rbx, %rax
    subq    %r11, %rax
    movsd   (%r10,%rax,8), %xmm1   # b_m1

    movq    %rbx, %rax
    addq    %r8, %rax
    movsd   (%r10,%rax,8), %xmm2   # b_jp1

    movq    %rbx, %rax
    subq    %r8, %rax
    movsd   (%r10,%rax,8), %xmm3   # b_jm1

    movq    %rbx, %rax
    incq    %rax
    movsd   (%r10,%rax,8), %xmm4   # b_kp1

    movq    %rbx, %rax
    decq    %rax
    movsd   (%r10,%rax,8), %xmm5   # b_km1

    movsd   (%r10,%rbx,8), %xmm6   # center

    movsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm7           # 2*center

    movapd  %xmm0, %xmm8
    subpd   %xmm7, %xmm8
    addpd   %xmm1, %xmm8
    mulsd   .Lconst125(%rip), %xmm8

    movapd  %xmm2, %xmm9
    subpd   %xmm7, %xmm9
    addpd   %xmm3, %xmm9
    mulsd   .Lconst125(%rip), %xmm9

    movapd  %xmm4, %xmm10
    subpd   %xmm7, %xmm10
    addpd   %xmm5, %xmm10
    mulsd   .Lconst125(%rip), %xmm10

    addpd   %xmm8, %xmm9
    addpd   %xmm9, %xmm10
    addpd   %xmm6, %xmm10

    movsd   %xmm10, (%r9,%rbx,8)

    incq    %r15
    jmp     .Lk2

.Lnextj2:
    incq    %r14
    jmp     .Lj2

.Lnexti2:
    incq    %r13
    jmp     .Li2

.Ldone2:

    incq    %r12
    jmp     .Ltloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lconst125:
    .double 0.125
