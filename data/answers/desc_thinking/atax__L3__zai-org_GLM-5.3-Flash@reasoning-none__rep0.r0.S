# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   tmp <- A * x        (m x n) matrix times (n) vector  -> m vector
#   y   <- A^T * tmp    transposed matrix times tmp      -> n vector
#
# System V AMD64 ABI, GNU assembler (AT&T syntax), Linux.
# Uses SSE2/AVX/AVX2 only (no AVX-512, no FMA). Makes no calls.
#
# Argument registers on entry:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl atax
    .type atax, @function

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %rbx          # rbx = x base
    movq    %r8,  %r13          # r13 = y base
    movq    %r9,  %r14          # r14 = tmp base
    movq    %rdi, %r15          # r15 = row counter (m)
    movq    %rsi, %r10          # r10 = n (elements)
    movq    %rsi, %r11
    andq    $-4,  %r11          # r11 = (n & ~3) elements -> vector part length
    shlq    $3,   %r11          # r11 = vector part length in BYTES (mult. of 32)

# ======================= part 1: tmp[i] = sum_j A[i][j]*x[j] ===============
    movq    %r12, %rdx          # rdx = current row of A
    movq    %r14, %r9           # r9  = current element of tmp
.Lax_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0
    xorl    %ecx, %ecx              # rcx = byte offset within row / x
    testq   %r11, %r11
    jz      .Lax_scal
.Lax_vec:
    vmovupd (%rdx,%rcx), %ymm2      # A[i][j..j+3]
    vmovupd (%rbx,%rcx), %ymm1      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0     # acc += A*x
    addq    $32,  %rcx
    cmpq    %r11, %rcx
    jb      .Lax_vec
.Lax_scal:
    movq    %r10, %rsi
    shlq    $3,   %rsi              # rsi = row end in bytes (n*8)
.Lax_scal_loop:
    cmpq    %rsi, %rcx
    jae     .Lax_store
    vmovsd  (%rdx,%rcx), %xmm1      # A[i][j]
    vmulsd  (%rbx,%rcx), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += ...
    addq    $8,   %rcx
    jmp     .Lax_scal_loop
.Lax_store:
    vmovsd  %xmm0, (%r9)            # tmp[i] = acc
    addq    $8,   %r9
    lea     (%rdx,%r10,8), %rdx     # advance A to next row (+= m? no: n*8)
    decq    %r15
    jnz     .Lax_row

# ============================ zero out y ===================================
    vpxor   %ymm1, %ymm1, %ymm1
    movq    %r13, %r8               # r8 = y base
    xorl    %ecx, %ecx
    testq   %r11, %r11
    jz      .Lzero_scal
.Lzero_vec:
    vmovupd %ymm1, (%r8,%rcx)
    addq    $32,  %rcx
    cmpq    %r11, %rcx
    jb      .Lzero_vec
.Lzero_scal:
    movq    %r10, %rsi
    shlq    $3,   %rsi              # n*8 bytes
.Lzero_scal_loop:
    cmpq    %rsi, %rcx
    jae     .Lzero_done
    vmovsd  %xmm1, (%r8,%rcx)       # low 64 bits of ymm1 are 0
    addq    $8,   %rcx
    jmp     .Lzero_scal_loop
.Lzero_done:

# ==================== part 2: y[j] = sum_i A[i][j]*tmp[i] ==================
# Accumulate row-wise into y: for each i, y[j] += tmp[i] * A[i][j],
# which streams A linearly instead of striding down its columns.
    movq    %r12, %rdx              # rdx = row 0 of A
    movq    %r14, %r9               # r9  = tmp[0]
    movq    %rdi, %r15              # row counter = m
.Lat_row:
    vbroadcastsd (%r9), %ymm2       # all four lanes = tmp[i]
    xorl    %ecx, %ecx
    testq   %r11, %r11
    jz      .Lat_scal
.Lat_vec:
    vmovupd (%r8,%rcx),  %ymm3      # y[j..j+3]
    vmovupd (%rdx,%rcx), %ymm4      # A[i][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm4     # tmp[i] * A[i][j..]
    vaddpd  %ymm4, %ymm3, %ymm3     # y += ...
    vmovupd %ymm3, (%r8,%rcx)
    addq    $32,  %rcx
    cmpq    %r11, %rcx
    jb      .Lat_vec
.Lat_scal:
    movq    %r10, %rsi
    shlq    $3,   %rsi              # n*8 bytes
.Lat_scal_loop:
    cmpq    %rsi, %rcx
    jae     .Lat_store
    vmovsd  (%r8,%rcx),  %xmm4      # y[j]
    vmulsd  (%rdx,%rcx), %xmm2, %xmm5   # tmp[i] * A[i][j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rcx)
    addq    $8,   %rcx
    jmp     .Lat_scal_loop
.Lat_store:
    addq    $8,   %r9
    lea     (%rdx,%r10,8), %rdx     # next row of A
    decq    %r15
    jnz     .Lat_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
