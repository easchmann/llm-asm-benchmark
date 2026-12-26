    .text
    .globl trmm
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # A: m x m unit lower triangular (row-major, only entries below diagonal are used)
    # B: m x n input/output (row-major)
    # Computes: B := alpha * (A^T) * B
trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers for stability
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movsd   %xmm0, %xmm14   # alpha
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Precompute strides in bytes
    leaq    (,%r12,8), %rbx # stride for A rows (m*8)
    leaq    (,%r13,8), %rbp # stride for B rows (n*8)

    # i = 0
    xorl    %r8d, %r8d

.Li_loop:
    cmpq    %r12, %r8
    jge     .Lend

    # Compute B_i = B + i*n*8
    movq    %r8, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %r11   # B_i

    # j_blk = 0
    xorl    %r9d, %r9d

.Lj_blk_loop:
    cmpq    %r13, %r9
    jge     .Lj_blk_done

    # If at least 4 columns remain, use AVX (4-wide) path
    leaq    4(%r9), %rax
    cmpq    %r13, %rax
    jg      .Lremainder

    # ---- 4-column block ----
    # acc = alpha * B_i[j..j+3]
    vmovupd (%r11,%r9,8), %ymm0
    vbroadcastsd %xmm14, %ymm15
    vmulpd  %ymm15, %ymm0, %ymm0

    # k = i+1
    leaq    1(%r8), %r10

    # aptr = A + (k*m + i)*8
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %rdi

    # bptr = B + (k*n + j_blk)*8
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    addq    %r15, %rax
    movq    %rax, %rsi

.Lk_loop4:
    cmpq    %r12, %r10
    jge     .Lk_done4

    # coeff = alpha * A[k][i]
    movsd   (%rdi), %xmm3
    mulsd   %xmm14, %xmm3
    vbroadcastsd %xmm3, %ymm1

    # load B[k][j..j+3] and add coeff * that
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # k++, update pointers
    incq    %r10
    addq    %rbx, %rdi      # aptr += m*8
    addq    %rbp, %rsi      # bptr += n*8
    jmp     .Lk_loop4

.Lk_done4:
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lj_blk_loop

    # ---- Scalar remainder (0-3 columns) ----
.Lremainder:
    movq    %r9, %rax       # j = j_blk

.Ls_col_loop:
    cmpq    %r13, %rax
    jge     .Lj_blk_done

    # sum = alpha * B_i[j]
    movsd   (%r11,%rax,8), %xmm0
    mulsd   %xmm14, %xmm0

    # k = i+1
    leaq    1(%r8), %r10

    # aptr = A + (k*m + i)*8
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r8, %rcx
    shlq    $3, %rcx
    addq    %r14, %rcx

    # bptr = B + (k*n + j)*8
    movq    %r10, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx

.Lk_loop_s:
    cmpq    %r12, %r10
    jge     .Lk_done_s

    # coeff = alpha * A[k][i]
    movsd   (%rcx), %xmm3
    mulsd   %xmm14, %xmm3
    # acc += coeff * B[k][j]
    movsd   (%rdx), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0

    incq    %r10
    addq    %rbx, %rcx      # aptr += m*8
    addq    %rbp, %rdx      # bptr += n*8
    jmp     .Lk_loop_s

.Lk_done_s:
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls_col_loop

.Lj_blk_done:
    incq    %r8
    jmp     .Li_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
