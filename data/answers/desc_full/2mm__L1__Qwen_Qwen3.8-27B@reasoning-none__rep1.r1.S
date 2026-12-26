.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V x86-64 calling convention:
# Integer/pointer args:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = tmp
#   %r9  = A
#   [rsp+8]  = B
#   [rsp+16] = C
#   [rsp+24] = D
# Float args:
#   %xmm0 = alpha
#   %xmm1 = beta

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save caller-saved xmm registers if needed, but we'll use local stack space
    # Save alpha and beta to stack for safekeeping
    movsd   %xmm0, -8(%rsp)     # alpha
    movsd   %xmm1, -16(%rsp)    # beta

    # Load B, C, D from stack
    # Entry rsp is now rsp + 6*8 + 48 = rsp + 96
    # B is at entry_rsp + 8 = rsp + 96 + 8 = rsp + 104
    # C is at entry_rsp + 16 = rsp + 112
    # D is at entry_rsp + 24 = rsp + 120
    movq    104(%rsp), %r12     # B
    movq    112(%rsp), %r13     # C
    movq    120(%rsp), %r14     # D

    # Register assignments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = tmp
    # %r9  = A
    # %r12 = B
    # %r13 = C
    # %r14 = D
    # %r15 = k (inner loop)
    # %rax = i
    # %rbx = j
    # %r10, %r11 = temporaries

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    xorq    %rax, %rax          # i = 0

.Lp1_i:
    cmpq    %rdi, %rax
    jge     .Lp1_done

    # A_row_base = A + i * nk * 8
    movq    %rdx, %r11
    imulq   %rax, %r11          # r11 = i * nk
    salq    $3, %r11
    addq    %r9, %r11           # r11 = &A[i][0]

    xorq    %rbx, %rbx          # j = 0

.Lp1_j:
    cmpq    %rsi, %rbx
    jge     .Lp1_next_i

    # sum = 0
    xorpd   %xmm0, %xmm0

    xorq    %r15, %r15          # k = 0

.Lp1_k:
    cmpq    %rdx, %r15
    jge     .Lp1_after_k

    # A[i][k] = A_row_base + k * 8
    movq    %r15, %r10
    salq    $3, %r10
    addq    %r11, %r10          # r10 = &A[i][k]
    movsd   (%r10), %xmm2       # xmm2 = A[i][k]

    # B[k][j] = B + (k * nj + j) * 8
    movq    %r15, %r10
    imulq   %rsi, %r10          # r10 = k * nj
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r12, %r10          # r10 = &B[k][j]
    movsd   (%r10), %xmm3       # xmm3 = B[k][j]

    mulsd   %xmm3, %xmm2        # xmm2 = A[i][k] * B[k][j]
    addsd   %xmm2, %xmm0        # sum += product

    incq    %r15
    jmp     .Lp1_k

.Lp1_after_k:
    # tmp[i][j] = alpha * sum
    movsd   -8(%rsp), %xmm1     # xmm1 = alpha
    mulsd   %xmm1, %xmm0        # xmm0 = alpha * sum

    # Store to tmp[i][j] = tmp + (i * nj + j) * 8
    movq    %rax, %r10
    imulq   %rsi, %r10          # r10 = i * nj
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r8, %r10           # r10 = &tmp[i][j]
    movsd   %xmm0, (%r10)

    incq    %rbx
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i

.Lp1_done:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    xorq    %rax, %rax          # i = 0

.Lp2_i:
    cmpq    %rdi, %rax
    jge     .Lp2_done

    # tmp_row_base = tmp + i * nj * 8
    movq    %rsi, %r11
    imulq   %rax, %r11          # r11 = i * nj
    salq    $3, %r11
    addq    %r8, %r11           # r11 = &tmp[i][0]

    xorq    %rbx, %rbx          # j = 0 (over nl)

.Lp2_j:
    cmpq    %rcx, %rbx
    jge     .Lp2_next_i

    # sum = 0
    xorpd   %xmm0, %xmm0

    xorq    %r15, %r15          # k = 0 (over nj)

.Lp2_k:
    cmpq    %rsi, %r15
    jge     .Lp2_after_k

    # tmp[i][k] = tmp_row_base + k * 8
    movq    %r15, %r10
    salq    $3, %r10
    addq    %r11, %r10          # r10 = &tmp[i][k]
    movsd   (%r10), %xmm2       # xmm2 = tmp[i][k]

    # C[k][j] = C + (k * nl + j) * 8
    movq    %r15, %r10
    imulq   %rcx, %r10          # r10 = k * nl
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r13, %r10          # r10 = &C[k][j]
    movsd   (%r10), %xmm3       # xmm3 = C[k][j]

    mulsd   %xmm3, %xmm2        # xmm2 = tmp[i][k] * C[k][j]
    addsd   %xmm2, %xmm0        # sum += product

    incq    %r15
    jmp     .Lp2_k

.Lp2_after_k:
    # D[i][j] = beta * D[i][j] + sum
    # D[i][j] address = D + (i * nl + j) * 8
    movq    %rax, %r10
    imulq   %rcx, %r10          # r10 = i * nl
    addq    %rbx, %r10
    salq    $3, %r10
    addq    %r14, %r10          # r10 = &D[i][j]

    movsd   (%r10), %xmm1       # xmm1 = D[i][j]
    movsd   -16(%rsp), %xmm2    # xmm2 = beta
    mulsd   %xmm2, %xmm1        # xmm1 = beta * D[i][j]
    addsd   %xmm0, %xmm1        # xmm1 = beta*D[i][j] + sum

    movsd   %xmm1, (%r10)       # D[i][j] = result

    incq    %rbx
    jmp     .Lp2_j

.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i

.Lp2_done:
    # Epilogue
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
