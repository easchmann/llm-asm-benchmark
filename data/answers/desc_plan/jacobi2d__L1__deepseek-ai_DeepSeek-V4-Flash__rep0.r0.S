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
    leaq    (%rsi,%rsi,8), %rax      # 9*n
    shlq    $3, %rax                  # 72*n? no, we want n*8 = (n<<3)
    # correct: row_size = n * 8
    movq    %rsi, %r14
    shlq    $3, %r14                # r14 = n*8 = row stride

    # for easier addressing, precompute offset of row i: i*row_size
    # and store row index limit: n-1 (exclusive) for i loop

    # tsteps loop
.Ltsteps_loop:
    testq   %rbx, %rbx
    jz      .Ldone

    # --- Pass 1: B from A ---
    # i = 1 ; i < n-1 ; i++
    movq    $1, %r15                # i = 1
    leaq    -1(%rbp), %rax          # n-1
    cmpq    %rax, %r15
    jge     .Lpass1_end             # if i >= n-1 skip

.Lpass1_row_loop:
    # compute row offsets
    movq    %r15, %rax
    imulq   %r14, %rax              # i*row_size
    leaq    (%r12,%rax), %r8        # A_row = A + offset
    leaq    (%r13,%rax), %r9        # B_row = B + offset

    # scalar j = 1
    # load neighbors for j=1, compute B[i][1]
    # B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movsd   8(%r8), %xmm0          # A[i][1]
    movsd   0(%r8), %xmm1          # A[i][0]
    addsd   %xmm1, %xmm0
    movsd   16(%r8), %xmm1         # A[i][2]
    addsd   %xmm1, %xmm0
    movsd   (%r8,%r14), %xmm1      # A[i+1][1] (next row)
    addsd   %xmm1, %xmm0
    movsd   (%r8), %xmm1           # A[i-1][1] same as A[i][1]?? no: A[i-1][1] = A_row - row_size + 8
    # correct: A[i-1][1] = *(r8 - r14 + 8)
    movq    %r8, %rax
    subq    %r14, %rax
    addsd   8(%rax), %xmm0         # + A[i-1][1]
    # multiply by 0.2
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, 8(%r9)          # B[i][1]

    # vector loop j = 2; j < n-2 ; j += 4
    movq    $2, %rcx                # j = 2
    leaq    -2(%rbp), %rax          # n-2
    cmpq    %rax, %rcx
    jge     .Lpass1_tail            # if j >= n-2, skip vector part

    # broadcast 0.2 to ymm6
    vbroadcastsd .LC0(%rip), %ymm6

.Lpass1_vec_loop:
    # check if j+3 >= n-2? we have j < n-2 guaranteed, and at least 4 left?
    # we will loop up to j < n-3 (since last interior is n-2) and handle tail later
    leaq    -3(%rbp), %rdi          # n-3
    cmpq    %rdi, %rcx
    jge     .Lpass1_tail            # if j >= n-3, leftover

    # load vectors:
    # center: A[i][j..j+3]
    vmovupd (%r8,%rcx,8), %ymm0
    # left: A[i][j-1..j+2]
    vmovupd -8(%r8,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # right: A[i][j+1..j+4]
    vmovupd 8(%r8,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # up: A[i-1][j..j+3]
    movq    %r8, %rax
    subq    %r14, %rax
    vmovupd (%rax,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # down: A[i+1][j..j+3]
    vmovupd (%r8,%r14,8), %ymm1
    vextractf128 $1, %ymm1, %xmm2   # not needed, use full
    vaddpd  (%r8,%r14,8), %ymm0, %ymm0   # wait, need add full ymm1
    # correct: vaddpd %ymm1, %ymm0, %ymm0
    # already had? let's redo cleanly:
    # reload down into ymm1 as we overwrote? better plan:
    # reload
    vmovupd (%r8,%rcx,8), %ymm0       # center
    vmovupd -8(%r8,%rcx,8), %ymm1     # left
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  8(%r8,%rcx,8), %ymm1     # right
    vaddpd   %ymm1, %ymm0, %ymm0
    movq     %r8, %rax
    subq     %r14, %rax
    vmovupd  (%rax,%rcx,8), %ymm1     # up
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  (%r8,%r14,8), %ymm1      # down (r8 + row_size)
    vaddpd   %ymm1, %ymm0, %ymm0

    vmulpd   %ymm6, %ymm0, %ymm0
    vmovupd  %ymm0, (%r9,%rcx,8)      # store to B[i][j..j+3]

    addq     $4, %rcx
    jmp      .Lpass1_vec_loop

.Lpass1_tail:
    # scalar j from rcx (current j) to n-2 inclusive
.Lpass1_scalar_tail_loop:
    leaq    -2(%rbp), %rax          # n-2
    cmpq    %rax, %rcx
    jg      .Lpass1_row_done        # if j > n-2, done with row

    # compute B[i][j]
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
    movsd   8(%r8), %xmm0
    movsd   0(%r8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%r8), %xmm1
    addsd   %xmm1, %xmm0
    movq    %r8, %rax
    subq    %r14, %rax
    addsd   8(%rax), %xmm0
    movq    %r8, %rax
    addq    %r14, %rax
    addsd   8(%rax), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, 8(%r9)

    # vector loop j=2 to n-3 step4
    movq    $2, %rcx
    leaq    -2(%rbp), %rax
    cmpq    %rax, %rcx
    jge     .Lpass2_tail

    vbroadcastsd .LC0(%rip), %ymm6

.Lpass2_vec_loop:
    leaq    -3(%rbp), %rdi
    cmpq    %rdi, %rcx
    jge     .Lpass2_tail

    vmovupd (%r8,%rcx,8), %ymm0
    vmovupd -8(%r8,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r8, %rax
    subq    %r14, %rax
    vmovupd (%rax,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r8,%r14,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)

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
