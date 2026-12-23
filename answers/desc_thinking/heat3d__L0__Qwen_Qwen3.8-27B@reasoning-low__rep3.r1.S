    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r12        # r12 = n
    movq    %rdx, %r13        # r13 = A
    movq    %rcx, %r14        # r14 = B

    # Compute strides (bytes)
    movq    %rsi, %r10
    salq    $3, %r10          # r10 = n * 8 = j_stride
    movq    %r10, %r11
    imulq   %rsi, %r11        # r11 = n * n * 8 = i_stride

    # Load floating-point constants
    movsd   .Lc_0125(%rip), %xmm6
    movsd   .Lc_025(%rip), %xmm7

.Lt_loop:
    # ============ Pass 1: B[i,j,k] = f(A) ============
    # rax = &A[i,j,k] (center)
    # r8  = &A[i-1,j,k]
    # r9  = &A[i,j-1,k]
    # rcx = &B[i,j,k] (destination)

    leaq    (%r13, %r11), %rax
    leaq    (%rax, %r10), %rax
    addq    $8, %rax              # rax = &A[1,1,1]

    leaq    (%r14, %r11), %rcx
    leaq    (%rcx, %r10), %rcx
    addq    $8, %rcx              # rcx = &B[1,1,1]

    movq    %rax, %r8
    subq    %r11, %r8             # r8 = &A[0,1,1]
    movq    %rax, %r9
    subq    %r10, %r9             # r9 = &A[1,0,1]

    movq    %r12, %rbp
    subq    $2, %rbp              # i count = n - 2

.Li1:
    movq    %r12, %rbx
    subq    $2, %rbx              # j count = n - 2

.Lj1:
    movq    %r12, %rdx
    subq    $2, %rdx              # k count = n - 2

.Lk1:
    movsd   (%rax), %xmm0         # center = A[i,j,k]
    movsd   (%rax,%r11), %xmm1    # A[i+1,j,k]
    addsd   (%r8), %xmm1          # += A[i-1,j,k]
    movsd   (%rax,%r10), %xmm3    # A[i,j+1,k]
    addsd   (%r9), %xmm3          # += A[i,j-1,k]
    movsd   8(%rax), %xmm5        # A[i,j,k+1]
    addsd   -8(%rax), %xmm5       # += A[i,j,k-1]
    addsd   %xmm3, %xmm1          # sum_i + sum_j
    addsd   %xmm5, %xmm1          # + sum_k
    mulsd   %xmm6, %xmm1          # 0.125 * sum6
    mulsd   %xmm7, %xmm0          # 0.25 * center
    addsd   %xmm1, %xmm0          # result
    movsd   %xmm0, (%rcx)         # B[i,j,k] = result

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %r8
    addq    $8, %r9
    decq    %rdx
    jne     .Lk1

    # Advance j: offset = 16 bytes
    addq    $16, %rax
    addq    $16, %rcx
    addq    $16, %r8
    addq    $16, %r9
    decq    %rbx
    jne     .Lj1

    # Advance i: offset = 2 * j_stride
    leaq    (%r10, %r10), %rsi
    addq    %rsi, %rax
    addq    %rsi, %rcx
    addq    %rsi, %r8
    addq    %rsi, %r9
    decq    %rbp
    jne     .Li1

    # ============ Pass 2: A[i,j,k] = f(B) ============
    leaq    (%r14, %r11), %rax
    leaq    (%rax, %r10), %rax
    addq    $8, %rax              # rax = &B[1,1,1]

    leaq    (%r13, %r11), %rcx
    leaq    (%rcx, %r10), %rcx
    addq    $8, %rcx              # rcx = &A[1,1,1]

    movq    %rax, %r8
    subq    %r11, %r8             # r8 = &B[0,1,1]
    movq    %rax, %r9
    subq    %r10, %r9             # r9 = &B[1,0,1]

    movq    %r12, %rbp
    subq    $2, %rbp

.Li2:
    movq    %r12, %rbx
    subq    $2, %rbx

.Lj2:
    movq    %r12, %rdx
    subq    $2, %rdx

.Lk2:
    movsd   (%rax), %xmm0
    movsd   (%rax,%r11), %xmm1
    addsd   (%r8), %xmm1
    movsd   (%rax,%r10), %xmm3
    addsd   (%r9), %xmm3
    movsd   8(%rax), %xmm5
    addsd   -8(%rax), %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %r8
    addq    $8, %r9
    decq    %rdx
    jne     .Lk2

    addq    $16, %rax
    addq    $16, %rcx
    addq    $16, %r8
    addq    $16, %r9
    decq    %rbx
    jne     .Lj2

    leaq    (%r10, %r10), %rsi
    addq    %rsi, %rax
    addq    %rsi, %rcx
    addq    %rsi, %r8
    addq    %rsi, %r9
    decq    %rbp
    jne     .Li2

    decq    %r15
    jne     .Lt_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lc_0125:
    .double 0.125
.Lc_025:
    .double 0.25
