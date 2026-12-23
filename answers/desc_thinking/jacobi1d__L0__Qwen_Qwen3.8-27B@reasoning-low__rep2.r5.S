    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4

jacobi1d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12       # r12 = tsteps
    mov    %rsi, %r13       # r13 = n
    mov    %rdx, %r14       # r14 = A
    mov    %rcx, %r15       # r15 = B

    # Load 1/3.0 into both lanes of xmm0
    movabs $0x3FD5555555555555, %rax
    movq   %rax, %xmm0
    unpcklpd %xmm0, %xmm0

.Louter:
    # === Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 ===
    mov    %r14, %rax              # src base = A (points to A[0])
    lea    8(%r15), %rbx           # dst base = &B[1]
    mov    %r13, %rcx
    subq   $2, %rcx               # rcx = n-2 (total elements to compute)

    mov    %rcx, %r11
    shrq   $1, %r11               # r11 = (n-2)/2 vector iterations

.Lvec1:
    test   %r11, %r11
    jz     .Lsc1
    movupd (%rax), %xmm1           # [A[k], A[k+1]]
    addpd  8(%rax), %xmm1          # [A[k]+A[k+1], A[k+1]+A[k+2]]
    addpd  16(%rax), %xmm1         # [sum for B[k+1], sum for B[k+2]]
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rbx)
    addq   $16, %rax
    addq   $16, %rbx
    decq   %r11
    jmp    .Lvec1

.Lsc1:
    # Scalar remainder: process 1 element if (n-2) is odd
    andq   $1, %rcx               # rcx = (n-2) & 1
    jz     .Lpass2
    movsd  (%rax), %xmm1
    addsd  8(%rax), %xmm1
    addsd  16(%rax), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rbx)

    # === Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 ===
    mov    %r15, %rax              # src base = B (points to B[0])
    lea    8(%r14), %rbx           # dst base = &A[1]
    mov    %r13, %rcx
    subq   $2, %rcx               # rcx = n-2

    mov    %rcx, %r11
    shrq   $1, %r11               # r11 = (n-2)/2

.Lvec2:
    test   %r11, %r11
    jz     .Lsc2
    movupd (%rax), %xmm1
    addpd  8(%rax), %xmm1
    addpd  16(%rax), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rbx)
    addq   $16, %rax
    addq   $16, %rbx
    decq   %r11
    jmp    .Lvec2

.Lsc2:
    andq   $1, %rcx               # rcx = (n-2) & 1
    jz     .Louter_done
    movsd  (%rax), %xmm1
    addsd  8(%rax), %xmm1
    addsd  16(%rax), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rbx)

.Louter_done:
    decq   %r12
    jnz    .Louter

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
