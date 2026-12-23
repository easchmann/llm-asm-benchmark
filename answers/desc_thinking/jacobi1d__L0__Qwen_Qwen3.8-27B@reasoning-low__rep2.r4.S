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

    # Load 1/3.0 into both packed-dp lanes of xmm0
    movabs $0x3FD5555555555555, %rax
    movq   %rax, %xmm0
    unpcklpd %xmm0, %xmm0

.Louter:
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0, i = 1..n-2 ----
    mov    %r14, %rax           # rax = A (source base)
    lea    8(%r15), %rbx       # rbx = &B[1] (dest)
    mov    %r13, %rcx
    sub    $2, %rcx            # rcx = n - 2
    shr    $1, %rcx            # rcx = (n-2)/2

    test   %rcx, %rcx
    jz     .Lvec1_done

.Lvec1:
    movupd (%rax), %xmm1
    addpd  8(%rax), %xmm1
    addpd  16(%rax), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rbx)
    add    $16, %rax
    add    $16, %rbx
    dec    %rcx
    jnz    .Lvec1

.Lvec1_done:
    # Scalar remainder if n is odd (n-2 is odd)
    test   $1, %r13
    jz     .Lpass2
    movsd  (%rax), %xmm1
    addsd  8(%rax), %xmm1
    addsd  16(%rax), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rbx)

.Lpass2:
    # ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0, i = 1..n-2 ----
    mov    %r15, %rax           # rax = B (source base)
    lea    8(%r14), %rbx       # rbx = &A[1] (dest)
    mov    %r13, %rcx
    sub    $2, %rcx
    shr    $1, %rcx

    test   %rcx, %rcx
    jz     .Lvec2_done

.Lvec2:
    movupd (%rax), %xmm1
    addpd  8(%rax), %xmm1
    addpd  16(%rax), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rbx)
    add    $16, %rax
    add    $16, %rbx
    dec    %rcx
    jnz    .Lvec2

.Lvec2_done:
    # Scalar remainder if n is odd (n-2 is odd)
    test   $1, %r13
    jz     .Louter_done
    movsd  (%rax), %xmm1
    addsd  8(%rax), %xmm1
    addsd  16(%rax), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rbx)

.Louter_done:
    dec    %r12
    jnz    .Louter

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
