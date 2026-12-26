.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V x86-64 ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   [rsp+8]  = B
#   [rsp+16] = C
#   [rsp+24] = D

# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Store arguments to local variables on stack
    # [rbp-40] = ni
    # [rbp-48] = nj
    # [rbp-56] = nk
    # [rbp-64] = nl
    # [rbp-72] = tmp
    # [rbp-80] = A
    # [rbp-88] = B
    # [rbp-96] = C
    # [rbp-104] = D
    # [rbp-112] = alpha
    # [rbp-120] = beta

    movq    %rdi, -40(%rbp)
    movq    %rsi, -48(%rbp)
    movq    %rdx, -56(%rbp)
    movq    %rcx, -64(%rbp)
    movq    %r8,  -72(%rbp)
    movq    %r9,  -80(%rbp)
    movq    8(%rbp), -88(%rbp)     # B
    movq    16(%rbp), -96(%rbp)    # C
    movq    24(%rbp), -104(%rbp)   # D
    movsd   %xmm0, -112(%rbp)      # alpha
    movsd   %xmm1, -120(%rbp)      # beta

    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj

    movq    $0, %r10          # i
.L1_i:
    movq    -40(%rbp), %r14   # ni
    cmpq    %r14, %r10
    jge     .L1_done
    movq    $0, %r11          # j
.L1_j:
    movq    -48(%rbp), %r14   # nj
    cmpq    %r14, %r11
    jge     .L1_next_i
    xorpd   %xmm2, %xmm2      # accumulator = 0.0
    movq    $0, %rbx          # k
.L1_k:
    movq    -56(%rbp), %r14   # nk
    cmpq    %r14, %rbx
    jge     .L1_k_done

    # A[i][k] = A[i * nk + k]
    movq    -56(%rbp), %r14   # nk
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -80(%rbp), %r14   # A
    movsd   (%r14, %rcx, 8), %xmm3

    # B[k][j] = B[k * nj + j]
    movq    -48(%rbp), %r14   # nj
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -88(%rbp), %r14   # B
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L1_k
.L1_k_done:

    # tmp[i][j] = alpha * accumulator
    movsd   -112(%rbp), %xmm0 # alpha
    mulsd   %xmm0, %xmm2
    movq    -48(%rbp), %r14   # nj
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -72(%rbp), %r14   # tmp
    movsd   %xmm2, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L1_j
.L1_next_i:
    incq    %r10
    jmp     .L1_i
.L1_done:

    # Part 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    # D is ni x nl, tmp is ni x nj, C is nj x nl

    movq    $0, %r10          # i
.L2_i:
    movq    -40(%rbp), %r14   # ni
    cmpq    %r14, %r10
    jge     .L2_done
    movq    $0, %r11          # l
.L2_l:
    movq    -64(%rbp), %r14   # nl
    cmpq    %r14, %r11
    jge     .L2_next_i
    xorpd   %xmm2, %xmm2      # accumulator = 0.0
    movq    $0, %rbx          # j
.L2_j:
    movq    -48(%rbp), %r14   # nj
    cmpq    %r14, %rbx
    jge     .L2_j_done

    # tmp[i][j] = tmp[i * nj + j]
    movq    -48(%rbp), %r14   # nj
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -72(%rbp), %r14   # tmp
    movsd   (%r14, %rcx, 8), %xmm3

    # C[j][l] = C[j * nl + l]
    movq    -64(%rbp), %r14   # nl
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -96(%rbp), %r14   # C
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L2_j
.L2_j_done:

    # D[i][l] = beta * D[i][l] + accumulator
    movq    -64(%rbp), %r14   # nl
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -104(%rbp), %r14  # D
    movsd   (%r14, %rcx, 8), %xmm3
    movsd   -120(%rbp), %xmm0 # beta
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L2_l
.L2_next_i:
    incq    %r10
    jmp     .L2_i
.L2_done:

    # Epilogue
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
