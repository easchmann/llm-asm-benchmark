    .file "jacobi2d.s"
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %rbp

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B
    imulq   $8, %r13, %rbx      # rbx = n*8 (row stride in bytes)

    # Load 0.2 broadcast into ymm0
    vbroadcastsd .Lc02(%rip), %ymm0

    movl    $0, %r10d           # phase: 0 = A->B, 1 = B->A

.tsteps_loop:
    testl   $1, %r10d
    jne     .phase1
    # Phase 0: compute B from A
    movq    %r14, %rdi          # src = A
    movq    %r15, %rbp          # dest = B
    jmp     .row_start
.phase1:
    # Phase 1: compute A from B
    movq    %r15, %rdi          # src = B
    movq    %r14, %rbp          # dest = A
    jmp     .row_start

.row_end:
    incl    %r10d
    cmpl    $2, %r10d
    jl      .tsteps_loop
    addq    $80, %rsp
    ret

.row_start:
    movl    $1, %r8d            # i = 1
    leaq    -1(%r13), %r9       # row_limit = n-1 (process while i < n-1)

.row_loop:
    cmpq    %r9, %r8
    jge     .row_end

    # Compute row base pointers
    movq    %r8, %rax
    imulq   %rbx, %rax           # rax = i * stride
    leaq    (%rdi, %rax), %rax   # rax = mid_row_base  (src + i*stride)
    movq    %rax, %r11
    subq    %rbx, %r11           # r11 = top_row_base  (src + (i-1)*stride)
    movq    %rax, %rdx
    addq    %rbx, %rdx           # rdx = bot_row_base  (src + (i+1)*stride)
    leaq    (%rbp, %rax), %rsi   # rsi = dest_row_base (dest + i*stride)

    # Advance all pointers to column j=1 (offset 8 bytes)
    addq    $8, %rax             # mid_ptr
    addq    $8, %r11            # top_ptr
    addq    $8, %rdx             # bot_ptr
    addq    $8, %rsi             # dest_ptr

    # Number of interior columns = n - 2
    movq    %r13, %rcx
    subq    $2, %rcx

    # Main loop: process 4 columns at a time with AVX
.col_main:
    cmpq    $4, %rcx
    jl      .col_tail

    # Load the five stencils (4 doubles each)
    vmovupd (%rax),       %ymm1   # mid:  A[i][j..j+3]
    vmovupd (%r11),       %ymm2   # top:  A[i-1][j..j+3]
    vmovupd (%rdx),       %ymm3   # bot:  A[i+1][j..j+3]
    vmovupd -8(%rax),     %ymm4   # left: A[i][j-1..j+2]
    vmovupd 8(%rax),      %ymm5   # right:A[i][j+1..j+4]

    # Sum all five and multiply by 0.2
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%rsi)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rax
    addq    $32, %r11
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .col_main

    # Tail: process remaining 0-3 columns scalar
.col_tail:
    testq   %rcx, %rcx
    jz      .col_done

.col_tail_loop:
    vmovsd  (%rax),     %xmm1   # mid
    vmovsd  (%r11),     %xmm2   # top
    vmovsd  (%rdx),     %xmm3   # bot
    vmovsd  -8(%rax),   %xmm4   # left
    vmovsd  8(%rax),    %xmm5   # right

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rsi)

    addq    $8, %rax
    addq    $8, %r11
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .col_tail_loop

.col_done:
    incq    %r8
    jmp     .row_loop

    .size jacobi2d, .-jacobi2d
