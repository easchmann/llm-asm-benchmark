    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.LC0:
    .quad 0.125
    .section .note.GNU-stack, "", @progbits
    .text

heat3d:
    # Args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $24, %rsp

    # Save A and B on stack
    movq    %rdx, 16(%rsp)   # A
    movq    %rcx, 24(%rsp)   # B

    # Register allocation:
    # %r11 = tsteps
    # %r12 = n
    # %r13 = n_bytes (n*8)
    # %r14 = nn_bytes (n*n*8)
    # %r15 = n-1
    # %rbx = src
    # %r8  = dst
    # %r9  = i
    # %r10 = j
    # %rdi = k
    # %xmm0 = 0.125

    movq    %rdi, %r11
    movq    %rsi, %r12
    movsd   .LC0(%rip), %xmm0

    movq    %r12, %r13
    salq    $3, %r13              # n_bytes

    movq    %r12, %r14
    mulq    %r12, %r14
    salq    $3, %r14              # nn_bytes

    lea     %r15, %r12, $-1       # n-1

    cmpq    $0, %r11
    jle     .Ldone
    cmpq    $3, %r12
    jl      .Ldone

.Ltstep:
    # Pass 1: src=A, dst=B
    movq    16(%rsp), %rbx
    movq    24(%rsp), %r8

    movq    $1, %r9
.Li1:
    cmpq    %r15, %r9
    jge     .Li1_done

    movq    $1, %r10
.Lj1:
    cmpq    %r15, %r10
    jge     .Lj1_done

    movq    $1, %rdi
.Lk1:
    cmpq    %r15, %rdi
    jge     .Lk1_done

    movq    %r9, %rax
    imulq   %r14, %rax
    movq    %r10, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %rax
    movq    %rdi, %rsi
    salq    $3, %rsi
    addq    %rsi, %rax
    lea     (%rbx, %rax), %rax

    movsd   (%rax), %xmm1
    movsd   (%rax, %r14), %xmm2
    lea     -8(%rax), %r15
    movsd   (%r15), %xmm3
    lea     %r15, %rax, 8
    movsd   (%r15), %xmm5

    lea     %rax, %r14, %r13
    movsd   (%rax), %xmm4

    lea     -8(%rax), %r15
    movsd   (%r15), %xmm7

    lea     8(%rax), %r15
    movsd   (%r15), %xmm6

    # D_i: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movsd   %xmm2, %xmm2
    subsd   %xmm1, %xmm2
    subsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2

    # D_j: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd   %xmm4, %xmm3
    subsd   %xmm1, %xmm3
    subsd   %xmm1, %xmm3
    addsd   %xmm5, %xmm3

    # D_k: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd   %xmm6, %xmm4
    subsd   %xmm1, %xmm4
    subsd   %xmm1, %xmm4
    addsd   %xmm7, %xmm4

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2

    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2

    subq    %rbx, %rax
    movsd   %xmm2, (%r8, %rax)

    addq    $1, %rdi
    jmp     .Lk1
.Lk1_done:
    addq    $1, %r10
    jmp     .Lj1
.Lj1_done:
    addq    $1, %r9
    jmp     .Li1
.Li1_done:

    # Pass 2: src=B, dst=A
    movq    24(%rsp), %rbx
    movq    16(%rsp), %r8

    movq    $1, %r9
.Li2:
    cmpq    %r15, %r9
    jge     .Li2_done

    movq    $1, %r10
.Lj2:
    cmpq    %r15, %r10
    jge     .Lj2_done

    movq    $1, %rdi
.Lk2:
    cmpq    %r15, %rdi
    jge     .Lk2_done

    movq    %r9, %rax
    imulq   %r14, %rax
    movq    %r10, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %rax
    movq    %rdi, %rsi
    salq    $3, %rsi
    addq    %rsi, %rax
    lea     (%rbx, %rax), %rax

    movsd   (%rax), %xmm1
    lea     %rax, %r14
    addq    %r14, %rax
    movsd   (%rax), %xmm2

    lea     -8(%rbx, %r9, 1), %rax
    movsd   (%rax), %xmm3

    lea     %rax, %r13
    addq    %r13, %rax
    movsd   (%rax), %xmm4

    lea     -8(%rax), %r15
    movsd   (%r15), %xmm5

    lea     8(%rax), %r15
    movsd   (%r15), %xmm6

    lea     -8(%rax), %r15
    movsd   (%r15), %xmm7

    # D_i: B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
    movsd   %xmm2, %xmm2
    subsd   %xmm1, %xmm2
    subsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2

    # D_j: B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
    movsd   %xmm4, %xmm3
    subsd   %xmm1, %xmm3
    subsd   %xmm1, %xmm3
    addsd   %xmm5, %xmm3

    # D_k: B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
    movsd   %xmm6, %xmm4
    subsd   %xmm1, %xmm4
    subsd   %xmm1, %xmm4
    addsd   %xmm7, %xmm4

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2

    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2

    subq    %rbx, %rax
    movsd   %xmm2, (%r8, %rax)

    addq    $1, %rdi
    jmp     .Lk2
.Lk2_done:
    addq    $1, %r10
    jmp     .Lj2
.Lj2_done:
    addq    $1, %r9
    jmp     .Li2
.Li2_done:

    decq    %r11
    jne     .Ltstep

.Ldone:
    addq    $24, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbx
    ret

    .size heat3d, .-heat3d
