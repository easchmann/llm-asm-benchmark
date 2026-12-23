# mvt: void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]      (row sweep)
# x2[i] += sum_j A[j*n+i] * y_2[j]      (column sweep, done via row-wise accumulation)
#
# Arguments (SysV):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

    .text
    .globl mvt
    .type mvt, @function
mvt:
    push    %r12

    test    %rdi, %rdi
    jle     .Ldone

    # ---------------------------------------------------------------
    # Loop 1: for each row i: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ---------------------------------------------------------------
    xor     %r10, %r10              # r10 = i
.row_loop:
    cmp     %rdi, %r10
    jge     .after_row_loop

    mov     %r10, %rax
    imul    %rdi, %rax              # rax = i*n
    lea     (%r9,%rax,8), %r11      # r11 = &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator
    xor     %r12, %r12              # r12 = j

.jloop1:
    mov     %rdi, %rax
    sub     %r12, %rax              # rax = n - j
    cmp     $4, %rax
    jl      .reduce1

    vmovupd (%r11,%r12,8), %ymm1
    vmovupd (%rcx,%r12,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r12
    jmp     .jloop1

.reduce1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # low 64 bits = full reduction so far

.tail_loop1:
    cmp     %rdi, %r12
    jge     .store1

    vmovsd  (%r11,%r12,8), %xmm1
    vmovsd  (%rcx,%r12,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %r12
    jmp     .tail_loop1

.store1:
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    inc     %r10
    jmp     .row_loop
.after_row_loop:

    # ---------------------------------------------------------------
    # Loop 2: for each j: x2[i] += A[j*n+i] * y_2[j]  (for all i)
    # This realizes x2[i] += sum_j A[j*n+i]*y_2[j] by accumulating
    # row-by-row into x2, vectorized over i.
    # ---------------------------------------------------------------
    xor     %r10, %r10              # r10 = j
.col_outer:
    cmp     %rdi, %r10
    jge     .after_col_outer

    mov     %r10, %rax
    imul    %rdi, %rax              # rax = j*n
    lea     (%r9,%rax,8), %r11      # r11 = &A[j*n]  (contiguous over i)

    vbroadcastsd (%r8,%r10,8), %ymm3   # broadcast y_2[j]

    xor     %r12, %r12              # r12 = i
.iloop2:
    mov     %rdi, %rax
    sub     %r12, %rax              # rax = n - i
    cmp     $4, %rax
    jl      .tail_loop2

    vmovupd (%r11,%r12,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%rdx,%r12,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r12,8)

    add     $4, %r12
    jmp     .iloop2

.tail_loop2:
    cmp     %rdi, %r12
    jge     .next_col

    vmovsd  (%r11,%r12,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rdx,%r12,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r12,8)

    inc     %r12
    jmp     .tail_loop2

.next_col:
    inc     %r10
    jmp     .col_outer
.after_col_outer:

.Ldone:
    vzeroupper
    pop     %r12
    ret

    .size mvt, .-mvt
