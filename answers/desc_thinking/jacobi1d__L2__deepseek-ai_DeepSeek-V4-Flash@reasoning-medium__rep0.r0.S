    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %rbp          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B
    leaq    -2(%rbp), %r14      # interior count = n - 2

    movupd  .L_three(%rip), %xmm5   # {3.0, 3.0}

    testq   %rbx, %rbx
    jz      .Ldone

.Ltloop:
    # ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    leaq    8(%r12), %rax       # &A[1]
    leaq    8(%r13), %rcx       # &B[1]
    movq    %r14, %rdx
    movq    %rdx, %r8
    shrq    $1, %r8
    je      .LB_tail

.LB_vec:
    movupd  -8(%rax), %xmm0
    movupd  (%rax), %xmm1
    movupd  8(%rax), %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm5, %xmm0
    movupd  %xmm0, (%rcx)

    addq    $16, %rax
    addq    $16, %rcx
    decq    %r8
    jne     .LB_vec

    andq    $1, %rdx
    je      .LB_done

.LB_tail:
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    divsd   .L_three(%rip), %xmm0
    movsd   %xmm0, (%rcx)

.LB_done:

    # ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
    leaq    8(%r13), %rax       # &B[1]
    leaq    8(%r12), %rcx       # &A[1]
    movq    %r14, %rdx
    movq    %rdx, %r8
    shrq    $1, %r8
    je      .LA_tail

.LA_vec:
    movupd  -8(%rax), %xmm0
    movupd  (%rax), %xmm1
    movupd  8(%rax), %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm5, %xmm0
    movupd  %xmm0, (%rcx)

    addq    $16, %rax
    addq    $16, %rcx
    decq    %r8
    jne     .LA_vec

    andq    $1, %rdx
    je      .LA_done

.LA_tail:
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    divsd   .L_three(%rip), %xmm0
    movsd   %xmm0, (%rcx)

.LA_done:
    decq    %rbx
    jne     .Ltloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .balign 16
.L_three:
    .quad   0x4008000000000000
    .quad   0x4008000000000000

    .section .note.GNU-stack,"",@progbits
