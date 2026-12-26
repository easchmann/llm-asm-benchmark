    .text
    .globl  trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V calling convention:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # m
    movq    %rsi, %r14          # n
    vbroadcastsd %xmm0, %ymm15  # broadcast alpha

    # If n == 0, return
    testq   %r14, %r14
    je      .L_done

    # Step 1: B = alpha * B (all rows)
    xorq    %r8, %r8            # i = 0
.L_scale_row:
    cmpq    %r13, %r8
    jge     .L_done_scale

    movq    %r8, %r9
    imulq   %r14, %r9           # i*n
    leaq    (%rcx,%r9,8), %r10  # B + i*n*8
    xorq    %rax, %rax          # column offset counter
    movq    %r14, %rbx          # n

.L_scale_col_avx:
    cmpq    $4, %rbx
    jl      .L_scale_col_sse
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rax,8)
    addq    $4, %rax
    subq    $4, %rbx
    jmp     .L_scale_col_avx

.L_scale_col_sse:
    cmpq    $2, %rbx
    jl      .L_scale_col_scalar
    vmovupd (%r10,%rax,8), %xmm1
    vmulpd  %xmm15, %xmm1, %xmm1
    vmovupd %xmm1, (%r10,%rax,8)
    addq    $2, %rax
    subq    $2, %rbx
    jmp     .L_scale_col_sse

.L_scale_col_scalar:
    testq   %rbx, %rbx
    je      .L_next_scale_row
.L_scale_one:
    movsd   (%r10,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rax,8)
    incq    %rax
    decq    %rbx
    jnz     .L_scale_one

.L_next_scale_row:
    incq    %r8
    jmp     .L_scale_row

.L_done_scale:

    # Step 2: For each column i, add contributions from rows k > i
    # For output row i, sum over k=i+1..m-1: alpha * A[k][i] * B[k][j]
    # Process i from 0 to m-1
    xorq    %r8, %r8            # i = 0 (row index in output)
.L_row_loop:
    cmpq    %r13, %r8
    jge     .L_done

    # For this row i, loop over k = i+1 .. m-1
    movq    %r8, %r9
    incq    %r9                 # k = i+1

.L_k_loop:
    cmpq    %r13, %r9
    jge     .L_next_i

    # compute a = alpha * A[k][i]
    movq    %r9, %rax
    imulq   %r13, %rax          # k*m
    addq    %r8, %rax           # k*m + i
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1

    # row_i = B + i*n
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rcx,%rax,8), %r10

    # row_k = B + k*n
    movq    %r9, %rax
    imulq   %r14, %rax
    leaq    (%rcx,%rax,8), %r11

    # vectorized column update: row_i += a * row_k
    xorq    %r12, %r12          # col offset in doubles
    movq    %r14, %rbx          # n

.L_update_avx:
    cmpq    $4, %rbx
    jl      .L_update_sse
    vmovupd (%r11,%r12,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%r12,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%r12,8)
    addq    $4, %r12
    subq    $4, %rbx
    jmp     .L_update_avx

.L_update_sse:
    cmpq    $2, %rbx
    jl      .L_update_scalar
    vmovupd (%r11,%r12,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovupd (%r10,%r12,8), %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovupd %xmm2, (%r10,%r12,8)
    addq    $2, %r12
    subq    $2, %rbx
    jmp     .L_update_sse

.L_update_scalar:
    testq   %rbx, %rbx
    je      .L_next_k
.L_update_one:
    movsd   (%r11,%r12,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r10,%r12,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10,%r12,8)
    incq    %r12
    decq    %rbx
    jnz     .L_update_one

.L_next_k:
    incq    %r9
    jmp     .L_k_loop

.L_next_i:
    incq    %r8
    jmp     .L_row_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
