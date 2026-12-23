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

    movupd .Ldiv3(%rip), %xmm0   # xmm0 = [1/3.0, 1/3.0]

.Louter:
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0, i = 1..n-2 ----
    mov    %r14, %rax           # rax = A (source base)
    lea    8(%r15), %rbx       # rbx = B + 8 (dest, points to B[1])
    mov    %r13, %rcx
    sub    $2, %rcx            # rcx = n - 2
    shr    $1, %rcx            # rcx = (n-2)/2 (number of 2-wide iterations)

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
    lea    8(%r14), %rbx       # rbx = A + 8 (dest, points to A[1])
    mov    %r13, %rcx
    sub    $2, %rcx
    shr    $1, %rcx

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

    .section .rodata
    .p2align 3
.Ldiv3:
    .double 0x3FF5555555555555   # 1.0/3.0
    .double 0x3FF5555555555555   # 1.0/3.0

    .section .note.GNU-stack,"",@progbits
