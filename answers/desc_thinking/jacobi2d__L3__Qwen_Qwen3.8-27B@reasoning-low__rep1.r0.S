    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .align 32
.LC0:
    .double 0.2

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Precompute constants
    movq    %r13, %r10
    shlq    $3, %r10            # r10 = n * 8 (row stride in bytes)

    movq    %r13, %rax
    subq    $2, %rax            # rax = n - 2
    movq    %rax, %r11
    andq    $3, %r9             # r9 = (n-2) % 4 (scalar tail length)
    shrq    $2, %r11            # r11 = (n-2) / 4 (vector groups per row)

    # Load 0.2 and broadcast to full YMM
    vmovsd  .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [0.2, 0.2, 0.2, 0.2]

.L_outer:
    # ========== Phase 1: src = A (r14), dst = B (r15) ==========
    movq    %r13, %rcx
    subq    $2, %rcx            # rcx = n-2 (row counter)
    movq    %r14, %rdi          # rdi = up_base   = A + 0
    leaq    (%r14, %r10), %rsi  # rsi = center_base = A + stride
    leaq    (%r14, %r10, 2), %rdx # rdx = down_base = A + 2*stride
    leaq    (%r15, %r10), %rax  # rax = dst_base  = B + stride

.L_row1:
    movq    $0, %rbp            # rbp = byte offset within row
    movq    %r11, %r8           # r8 = number of 256-bit vectors

.L_vec1:
    vmovupd (%rsi, %rbp), %ymm1       # left:   center[0..3]  (cols j-1..j+2)
    vmovupd 8(%rsi, %rbp), %ymm2      # center: center[1..4]  (cols j..j+3)
    vmovupd 16(%rsi, %rbp), %ymm3     # right:  center[2..5]  (cols j+1..j+4)
    vmovupd 8(%rdi, %rbp), %ymm4      # up:     up[1..4]
    vmovupd 8(%rdx, %rbp), %ymm5      # down:   down[1..4]

    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 8(%rax, %rbp), %ymm1      # store to dst[1..4]

    addq    $32, %rbp
    decq    %r8
    jne     .L_vec1

    # Scalar tail (0 to 3 remaining elements)
    addq    $8, %rbp            # advance to first tail element
    movq    %r9, %r8            # r8 = tail count

.L_tail1:
    movsd   (%rdi, %rbp), %xmm1       # up
    movsd   (%rsi, %rbp), %xmm2       # center
    movsd   (%rdx, %rbp), %xmm3       # down
    movsd   -8(%rsi, %rbp), %xmm4     # left
    movsd   8(%rsi, %rbp), %xmm5      # right

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%rax, %rbp)       # store

    addq    $8, %rbp
    decq    %r8
    jne     .L_tail1

    # Advance row pointers
    addq    %r10, %rdi
    addq    %r10, %rsi
    addq    %r10, %rdx
    addq    %r10, %rax
    decq    %rcx
    jne     .L_row1

    # ========== Phase 2: src = B (r15), dst = A (r14) ==========
    movq    %r13, %rcx
    subq    $2, %rcx
    movq    %r15, %rdi          # rdi = up_base   = B + 0
    leaq    (%r15, %r10), %rsi  # rsi = center_base = B + stride
    leaq    (%r15, %r10, 2), %rdx # rdx = down_base = B + 2*stride
    leaq    (%r14, %r10), %rax  # rax = dst_base  = A + stride

.L_row2:
    movq    $0, %rbp
    movq    %r11, %r8

.L_vec2:
    vmovupd (%rsi, %rbp), %ymm1
    vmovupd 8(%rsi, %rbp), %ymm2
    vmovupd 16(%rsi, %rbp), %ymm3
    vmovupd 8(%rdi, %rbp), %ymm4
    vmovupd 8(%rdx, %rbp), %ymm5

    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 8(%rax, %rbp), %ymm1

    addq    $32, %rbp
    decq    %r8
    jne     .L_vec2

    # Scalar tail
    addq    $8, %rbp
    movq    %r9, %r8

.L_tail2:
    movsd   (%rdi, %rbp), %xmm1
    movsd   (%rsi, %rbp), %xmm2
    movsd   (%rdx, %rbp), %xmm3
    movsd   -8(%rsi, %rbp), %xmm4
    movsd   8(%rsi, %rbp), %xmm5

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%rax, %rbp)

    addq    $8, %rbp
    decq    %r8
    jne     .L_tail2

    addq    %r10, %rdi
    addq    %r10, %rsi
    addq    %r10, %rdx
    addq    %r10, %rax
    decq    %rcx
    jne     .L_row2

    decq    %r12
    jne     .L_outer

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
