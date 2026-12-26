    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r13 = row stride in bytes = n * 8
    mov     %rsi, %r13
    shl     $3, %r13

    # r12 = n-2 (interior size)
    mov     %rsi, %r12
    sub     $2, %r12

    # r10 = tsteps counter
    mov     %rdi, %r10

    # Constants: 0.2 in xmm0 (scalar) and ymm1 (broadcast)
    movsd   .L_0p2(%rip), %xmm0
    vbroadcastsd .L_0p2(%rip), %ymm1

    # Check if interior is at least 4 columns wide for vectorization
    cmp     $4, %r12
    jl      .L_scalar_only

    # Save vector start/end indices for reuse
    # rbx = vector_end = n-5 (because j <= n-5 for 4 columns)
    mov     %rsi, %rbx
    sub     $5, %rbx

.L_tstep_loop:
    # ---- Pass 1: B = f(A) ----
    mov     $1, %r11                # i = 1
.L_row_loop_1:
    cmp     %r12, %r11
    jg      .L_pass1_done

    # Compute row pointers
    mov     %r11, %rax
    imul    %r13, %rax
    add     %rdx, %rax              # rax = &A[i][0]
    mov     %rax, %r14              # r14 = A row base

    mov     %r11, %rax
    imul    %r13, %rax
    add     %rcx, %rax              # rax = &B[i][0]
    mov     %rax, %r15              # r15 = B row base

    # Vector loop: for j = 1; j <= n-5; j += 4
    mov     $1, %r8                 # j = 1
.L_vec_loop_1:
    cmp     %rbx, %r8
    jg      .L_vec_tail_1

    # Load current row elements: A[i][j..j+3]
    vmovupd (%r14,%r8,8), %ymm2     # current
    vmovupd -8(%r14,%r8,8), %ymm3   # left (j-1..j+2)
    vmovupd 8(%r14,%r8,8), %ymm4    # right (j+1..j+4)
    vmovupd (%r14,%r8,8), %ymm5     # will re-load for down, but use offset
    # Up row: i-1
    mov     %r11, %rax
    sub     $1, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    vmovupd (%rax,%r8,8), %ymm6     # up
    # Down row: i+1
    mov     %r11, %rax
    add     $1, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    vmovupd (%rax,%r8,8), %ymm7     # down

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2

    vmovupd %ymm2, (%r15,%r8,8)     # store to B[i][j..j+3]

    add     $4, %r8
    jmp     .L_vec_loop_1

.L_vec_tail_1:
    # Scalar tail for remaining columns
    mov     %r8, %r9                # start j from vector loop end
.L_tail_loop_1:
    cmp     %r12, %r9
    jg      .L_row_done_1

    # Compute scalar sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]
    mov     (%r14,%r9,8), %xmm2     # current
    mov     -8(%r14,%r9,8), %xmm3   # left
    mov     8(%r14,%r9,8), %xmm4    # right
    mov     %r11, %rax
    sub     $1, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    movsd   (%rax,%r9,8), %xmm5     # up
    mov     %r11, %rax
    add     $1, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    movsd   (%rax,%r9,8), %xmm6     # down

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2

    movsd   %xmm2, (%r15,%r9,8)     # store to B

    inc     %r9
    jmp     .L_tail_loop_1

.L_row_done_1:
    inc     %r11                     # i++
    jmp     .L_row_loop_1

.L_pass1_done:

    # ---- Pass 2: A = f(B) ----
    mov     $1, %r11                 # i = 1
.L_row_loop_2:
    cmp     %r12, %r11
    jg      .L_pass2_done

    # Compute row pointers (swap source/dest)
    mov     %r11, %rax
    imul    %r13, %rax
    add     %rcx, %rax              # rax = &B[i][0]
    mov     %rax, %r14              # r14 = B row base

    mov     %r11, %rax
    imul    %r13, %rax
    add     %rdx, %rax              # rax = &A[i][0]
    mov     %rax, %r15              # r15 = A row base

    # Vector loop: for j = 1; j <= n-5; j += 4
    mov     $1, %r8                 # j = 1
.L_vec_loop_2:
    cmp     %rbx, %r8
    jg      .L_vec_tail_2

    # Load from B
    vmovupd (%r14,%r8,8), %ymm2     # current
    vmovupd -8(%r14,%r8,8), %ymm3   # left
    vmovupd 8(%r14,%r8,8), %ymm4    # right
    # Up row: i-1
    mov     %r11, %rax
    sub     $1, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    vmovupd (%rax,%r8,8), %ymm6     # up
    # Down row: i+1
    mov     %r11, %rax
    add     $1, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    vmovupd (%rax,%r8,8), %ymm7     # down

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2

    vmovupd %ymm2, (%r15,%r8,8)     # store to A

    add     $4, %r8
    jmp     .L_vec_loop_2

.L_vec_tail_2:
    mov     %r8, %r9
.L_tail_loop_2:
    cmp     %r12, %r9
    jg      .L_row_done_2

    mov     (%r14,%r9,8), %xmm2     # current
    mov     -8(%r14,%r9,8), %xmm3   # left
    mov     8(%r14,%r9,8), %xmm4    # right
    mov     %r11, %rax
    sub     $1, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    movsd   (%rax,%r9,8), %xmm5     # up
    mov     %r11, %rax
    add     $1, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    movsd   (%rax,%r9,8), %xmm6     # down

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2

    movsd   %xmm2, (%r15,%r9,8)     # store to A

    inc     %r9
    jmp     .L_tail_loop_2

.L_row_done_2:
    inc     %r11
    jmp     .L_row_loop_2

.L_pass2_done:
    dec     %r10
    jnz     .L_tstep_loop
    jmp     .L_done

# ---- Scalar-only path (n <= 4) ----
.L_scalar_only:
    mov     $1, %r11                 # i = 1
.L_scalar_row_loop_1:
    cmp     %r12, %r11
    jg      .L_scalar_pass1_done

    mov     %r11, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    mov     %rax, %r14

    mov     %r11, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    mov     %rax, %r15

    mov     $1, %r8
.L_scalar_col_loop_1:
    cmp     %r12, %r8
    jg      .L_scalar_row_done_1

    mov     (%r14,%r8,8), %xmm2
    mov     -8(%r14,%r8,8), %xmm3
    mov     8(%r14,%r8,8), %xmm4
    mov     %r11, %rax
    sub     $1, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    movsd   (%rax,%r8,8), %xmm5
    mov     %r11, %rax
    add     $1, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    movsd   (%rax,%r8,8), %xmm6

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2

    movsd   %xmm2, (%r15,%r8,8)

    inc     %r8
    jmp     .L_scalar_col_loop_1

.L_scalar_row_done_1:
    inc     %r11
    jmp     .L_scalar_row_loop_1

.L_scalar_pass1_done:

    # Scalar pass 2
    mov     $1, %r11
.L_scalar_row_loop_2:
    cmp     %r12, %r11
    jg      .L_scalar_pass2_done

    mov     %r11, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    mov     %rax, %r14

    mov     %r11, %rax
    imul    %r13, %rax
    add     %rdx, %rax
    mov     %rax, %r15

    mov     $1, %r8
.L_scalar_col_loop_2:
    cmp     %r12, %r8
    jg      .L_scalar_row_done_2

    mov     (%r14,%r8,8), %xmm2
    mov     -8(%r14,%r8,8), %xmm3
    mov     8(%r14,%r8,8), %xmm4
    mov     %r11, %rax
    sub     $1, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    movsd   (%rax,%r8,8), %xmm5
    mov     %r11, %rax
    add     $1, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    movsd   (%rax,%r8,8), %xmm6

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2

    movsd   %xmm2, (%r15,%r8,8)

    inc     %r8
    jmp     .L_scalar_col_loop_2

.L_scalar_row_done_2:
    inc     %r11
    jmp     .L_scalar_row_loop_2

.L_scalar_pass2_done:
    dec     %r10
    jnz     .L_scalar_only

.L_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
.L_0p2:
    .double 0.2
