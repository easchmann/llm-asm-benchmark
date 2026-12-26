.text
.globl jacobi2d
.type jacobi2d, @function

.align 16
.LC0:
    .double 0.2

.text
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # save arguments
    movq    %rdi, %rbx          # tsteps iteration count
    movq    %rsi, %rbp          # n
    movq    %rdx, %r12          # A base
    movq    %rcx, %r13          # B base

    # row size in bytes = n * 8
    movq    %rsi, %r14
    shlq    $3, %r14            # r14 = n*8 = row stride

    # tsteps loop
.Ltsteps_loop:
    testq   %rbx, %rbx
    jz      .Ldone

    # --- Pass 1: B from A ---
    # i = 1 ; i < n-1 ; i++
    movq    $1, %r15            # i = 1
    leaq    -1(%rbp), %rax      # n-1
    cmpq    %rax, %r15
    jge     .Lpass1_end

.Lpass1_row_loop:
    # compute row offsets
    movq    %r15, %rax
    imulq   %r14, %rax          # i*row_size
    leaq    (%r12,%rax), %r8    # A_row = A + offset
    leaq    (%r13,%rax), %r9    # B_row = B + offset

    # scalar j = 1
    movsd   8(%r8), %xmm0       # A[i][1]
    movsd   0(%r8), %xmm1       # A[i][0]
    addsd   %xmm1, %xmm0
    movsd   16(%r8), %xmm1      # A[i][2]
    addsd   %xmm1, %xmm0
    movq    %r8, %rax
    subq    %r14, %rax
    addsd   8(%rax), %xmm0      # A[i-1][1]
    movq    %r8, %rax
    addq    %r14, %rax
    addsd   8(%rax), %xmm0      # A[i+1][1]
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, 8(%r9)       # B[i][1]

    # vector loop j = 2; j <= n-4 ; j += 4 (so j+3 <= n-2)
    # note: we handle scalar j for last element separately
    movq    $2, %rcx            # j = 2
    leaq    -5(%rbp), %rax      # n-5, so that j+3 <= n-2
    cmpq    %rax, %rcx
    jg      .Lpass1_tail

    vbroadcastsd .LC0(%rip), %ymm6

.Lpass1_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lpass1_tail        # if j > n-5, no full vector

    # load vectors:
    vmovupd (%r8,%rcx,8), %ymm0       # center: A[i][j..j+3]
    vmovupd -8(%r8,%rcx,8), %ymm1     # left: A[i][j-1..j+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8,%rcx,8), %ymm1      # right: A[i][j+1..j+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r8, %rax
    subq    %r14, %rax
    vmovupd (%rax,%rcx,8), %ymm1      # up: A[i-1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r8, %rax
    addq    %r14, %rax
    vmovupd (%rax,%rcx,8), %ymm1      # down: A[i+1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)       # store to B[i][j..j+3]

    addq    $4, %rcx
    jmp     .Lpass1_vec_loop

.Lpass1_tail:
    # scalar j from rcx to n-2 inclusive
.Lpass1_scalar_tail_loop:
    leaq    -2(%rbp), %rax      # n-2
    cmpq    %rax, %rcx
    jg      .Lpass1_row_done

    movsd   (%r8,%rcx,8), %xmm0      # A[i][j]
    movsd   -8(%r8,%rcx,8), %xmm1    # A[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%r8,%rcx,8), %xmm1     # A[i][j+1]
    addsd   %xmm1, %xmm0
    movq    %r8, %rax
    subq    %r14, %rax
    addsd   (%rax,%rcx,8), %xmm0     # A[i-1][j]
    movq    %r8, %rax
    addq    %r14, %rax
    addsd   (%rax,%rcx,8), %xmm0     # A[i+1][j]
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r9,%rcx,8)      # B[i][j]

    incq    %rcx
    jmp     .Lpass1_scalar_tail_loop

.Lpass1_row_done:
    incq    %r15
    leaq    -1(%rbp), %rax
    cmpq    %rax, %r15
    jl      .Lpass1_row_loop

.Lpass1_end:

    # --- Pass 2: A from B ---
    # i = 1 ; i < n-1 ; i++
    movq    $1, %r15
    leaq    -1(%rbp), %rax
    cmpq    %rax, %r15
    jge     .Lpass2_end

.Lpass2_row_loop:
    movq    %r15, %rax
    imulq   %r14, %rax
    leaq    (%r13,%rax), %r8        # B_row
    leaq    (%r12,%rax), %r9        # A_row

    # scalar j=1
    movsd   8(%r8), %xmm0       # B[i][1]
    movsd   0(%r8), %xmm1       # B[i][0]
    addsd   %xmm1, %xmm0
    movsd   16(%r8), %xmm1      # B[i][2]
    addsd   %xmm1, %xmm0
    movq    %r8, %rax
    subq    %r14, %rax
    addsd   8(%rax), %xmm0      # B[i-1][1]
    movq    %r8, %rax
    addq    %r14, %rax
    addsd   8(%rax), %xmm0      # B[i+1][1]
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, 8(%r9)       # A[i][1]

    # vector loop j=2 to n-5 step 4 (so j+3 <= n-2)
    movq    $2, %rcx
    leaq    -5(%rbp), %rax
    cmpq    %rax, %rcx
    jg      .Lpass2_tail

    vbroadcastsd .LC0(%rip), %ymm6

.Lpass2_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lpass2_tail

    vmovupd (%r8,%rcx,8), %ymm0       # center: B[i][j..j+3]
    vmovupd -8(%r8,%rcx,8), %ymm1     # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8,%rcx,8), %ymm1      # right
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r8, %rax
    subq    %r14, %rax
    vmovupd (%rax,%rcx,8), %ymm1      # up
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r8, %rax
    addq    %r14, %rax
    vmovupd (%rax,%rcx,8), %ymm1      # down
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)       # store to A[i][j..j+3]

    addq    $4, %rcx
    jmp     .Lpass2_vec_loop

.Lpass2_tail:
.Lpass2_scalar_tail_loop:
    leaq    -2(%rbp), %rax
    cmpq    %rax, %rcx
    jg      .Lpass2_row_done

    movsd   (%r8,%rcx,8), %xmm0
    movsd   -8(%r8,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r8,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    movq    %r8, %rax
    subq    %r14, %rax
    addsd   (%rax,%rcx,8), %xmm0
    movq    %r8, %rax
    addq    %r14, %rax
    addsd   (%rax,%rcx,8), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r9,%rcx,8)

    incq    %rcx
    jmp     .Lpass2_scalar_tail_loop

.Lpass2_row_done:
    incq    %r15
    leaq    -1(%rbp), %rax
    cmpq    %rax, %r15
    jl      .Lpass2_row_loop

.Lpass2_end:

    decq    %rbx
    jmp     .Ltsteps_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
