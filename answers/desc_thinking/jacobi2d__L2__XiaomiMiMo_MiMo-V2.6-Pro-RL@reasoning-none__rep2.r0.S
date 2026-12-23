    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # tsteps
    movq    %rsi, %r9               # n
    movq    %rdx, %r10              # A
    movq    %rcx, %r11              # B

    # if n < 3 or tsteps < 1: nothing to do
    cmpq    $3, %r9
    jl      .Lret
    cmpq    $1, %r12
    jl      .Lret

    # load constant 0.2 into ymm15 (broadcast)
    vbroadcastsd .LC0(%rip), %ymm15

    # stride in bytes = n * 8
    movq    %r9, %r8
    shlq    $3, %r8                 # nbytes row

    movq    %r12, %rbx              # t loop counter
.Lt:
    # ---------- compute B_{i,j} = 0.2*(A_{i,j} + A_{i,j-1} + A_{i,j+1} + A_{i+1,j} + A_{i-1,j}) ----------
    # row iter: r13 = i from 1 to n-2
    movq    $1, %r13
.Lrow1:
    cmpq    %r9, %r13
    jge     .Lrow1done

    # row pointers:
    # cur = A + (i)*n*8
    movq    %r13, %rax      # i * n * 8
    imulq   %r9, %rax
    shlq    $3, %rax
    leaq    (%r10, %rax), %r14      # &A[i][0]
    leaq    (%r11, %rax), %r15      # &B[i][0]
    leaq    (%r14, %r8), %rdi       # &A[i+1][0]
    subq    %r8, %r14               # &A[i-1][0]  -- careful keep separate
    # Let's redo with distinct registers
    # Refactor: use rsi for cur row A_i; rdx for A_{i-1}; rcx for A_{i+1}; and r15 = B_i

Let me restart the inner loop carefully with explicit registers:

