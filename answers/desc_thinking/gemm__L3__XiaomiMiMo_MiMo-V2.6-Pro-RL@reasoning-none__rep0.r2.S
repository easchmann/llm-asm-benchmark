    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)

# SysV AMD64:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved regs
    movq    %rdi, %r8       # ni
    movq    %rsi, %r9       # nj
    movq    %rdx, %r10      # nk
    movq    %rcx, %r13      # C
    # r8 currently holds A; need to reload after saving ni elsewhere
    # Oops — let's redo the register assignment properly below.

    # Reload saved args properly
    movq    %rdi, %rax      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # C
    movq    %r8,  %r14      # A
    movq    %r9,  %r15      # B

    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)  # alpha
    movsd   %xmm1, 8(%rsp)  # beta

    # ================================================
    # Phase 1: C = beta * C
    # ================================================
    movsd   8(%rsp), %xmm0  # xmm0 = beta

    # Check if beta == 1.0
    movsd   .Lone(%rip), %xmm2
    ucomisd %xmm0, %xmm2
    je      .Lscal_done

    # count = ni * nj
    movq    %rax, %rcx      # ni
    imulq   %r11, %rcx      # ni * nj
    movq    %r13, %rsi      # C pointer

    movsd   %xmm0, %xmm3
    unpcklpd %xmm3, %xmm3   # both lanes = beta

    movq    %rcx, %rdx
    shrq    $1, %rdx        # number of 2-element chunks
    jz      .Lscal_tail

.Lscal_vec:
    movupd  (%rsi), %xmm2
    mulpd   %xmm3, %xmm2
    movupd  %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $1, %rdx
    jnz     .Lscal_vec

.Lscal_tail:
    andq    $1, %rcx
    jz      .Lscal_done

    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)

.Lscal_done:

    # ================================================
    # Phase 2: C += alpha * (A * B)
    # ================================================
    movsd   0(%rsp), %xmm3   # xmm3 = alpha

    xorq    %rbx, %rbx       # i = 0

.Li_loop:
    cmpq    %rax, %rbx
    jge     .Lmain_done

    # A_row_base = A + i * nk
    movq    %rbx, %r8
    imulq   %r12, %r8
    leaq    (%r14, %r8, 8), %r8   # r8 = &A[i][0]

    # C_row_base = C + i * nj
    movq    %rbx, %r9
    imulq   %r11, %r9
    leaq    (%r13, %r9, 8), %r9   # r9 = &C[i][0]

    xorq    %rbp, %rbp            # j = 0

.Lj_loop:
    cmpq    %r11, %rbp
    jge     .Lj_done

    # B_col_start = B + j
    leaq    (%r15, %rbp, 8), %rsi # rsi = &B[0][j]

    # C element pointer = C_row_base + j
    leaq    (%r9, %rbp, 8), %rdi   # rdi = &C[i][j]

    # Dot product: sum over k
    xorpd   %xmm2, %xmm2           # accumulator = 0.0

    xorq    %rdx, %rdx            # k = 0

.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    movsd   (%r8, %rdx, 8), %xmm4   # A[i][k]
    movsd   (%rsi), %xmm5           # B[k][j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    # Advance B pointer to next row same column
    addq    %r11, %rsi              # rsi += nj (in doubles)

    incq    %rdx
    jmp     .Lk_loop

.Lk_done:
    # C[i][j] += alpha * sum
    mulsd   %xmm3, %xmm2
    addsd   (%rdi), %xmm2
    movsd   %xmm2, (%rdi)

    incq    %rbp
    jmp     .Lj_loop

.Lj_done:
    incq    %rbx
    jmp     .Li_loop

.Lmain_done:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lone:
    .double 1.0
