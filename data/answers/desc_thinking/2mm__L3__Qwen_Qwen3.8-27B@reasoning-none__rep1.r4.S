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
    subq    $128, %rsp

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # At this point, rsp = rbp - 128 - 56 = rbp - 184
    # Original stack args: [old_rsp+8]=B, [old_rsp+16]=C, [old_rsp+24]=D
    # old_rsp = rbp
    # So B is at rbp+8, C at rbp+16, D at rbp+24

    # Store scalar/pointer args to local variables
    # We'll use offsets from rbp for clarity
    # [rbp-8]  = ni   (but rbp-8 is within the 128-byte alloc? No, rbp points to saved rbp)
    # Let's use:
    # [rbp-16] = ni
    # [rbp-24] = nj
    # [rbp-32] = nk
    # [rbp-40] = nl
    # [rbp-48] = tmp
    # [rbp-56] = A
    # [rbp-64] = B
    # [rbp-72] = C
    # [rbp-80] = D
    # [rbp-88] = alpha
    # [rbp-96] = beta

    movq    %rdi, -16(%rbp)    # ni
    movq    %rsi, -24(%rbp)    # nj
    movq    %rdx, -32(%rbp)    # nk
    movq    %rcx, -40(%rbp)    # nl
    movq    %r8,  -48(%rbp)    # tmp
    movq    %r9,  -56(%rbp)    # A
    movq    8(%rbp), -64(%rbp) # B
    movq    16(%rbp), -72(%rbp)# C
    movq    24(%rbp), -80(%rbp)# D
    movsd   %xmm0, -88(%rbp)   # alpha
    movsd   %xmm1, -96(%rbp)   # beta

    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # i from 0 to ni-1
    # j from 0 to nj-1
    # k from 0 to nk-1
    # A[i][k] = A[i*nk + k], B[k][j] = B[k*nj + j], tmp[i][j] = tmp[i*nj + j]

    movq    $0, %r10          # i = 0
.L1_i:
    movq    -16(%rbp), %r14   # ni
    cmpq    %r14, %r10
    jge     .L1_done
    movq    $0, %r11          # j = 0
.L1_j:
    movq    -24(%rbp), %r14   # nj
    cmpq    %r14, %r11
    jge     .L1_next_i
    xorpd   %xmm2, %xmm2      # accumulator = 0.0
    movq    $0, %rbx          # k = 0
.L1_k:
    movq    -32(%rbp), %r14   # nk
    cmpq    %r14, %rbx
    jge     .L1_k_done

    # A[i][k] = A[i * nk + k]
    movq    -32(%rbp), %r14   # nk
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -56(%rbp), %r14   # A
    movsd   (%r14, %rcx, 8), %xmm3

    # B[k][j] = B[k * nj + j]
    movq    -24(%rbp), %r14   # nj
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -64(%rbp), %r14   # B
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L1_k
.L1_k_done:

    # tmp[i][j] = alpha * accumulator
    movsd   -88(%rbp), %xmm0  # alpha
    mulsd   %xmm0, %xmm2
    movq    -24(%rbp), %r14   # nj
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -48(%rbp), %r14   # tmp
    movsd   %xmm2, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L1_j
.L1_next_i:
    incq    %r10
    jmp     .L1_i
.L1_done:

    # Part 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    # i from 0 to ni-1
    # l from 0 to nl-1
    # j from 0 to nj-1
    # tmp[i][j] = tmp[i*nj + j], C[j][l] = C[j*nl + l], D[i][l] = D[i*nl + l]

    movq    $0, %r10          # i = 0
.L2_i:
    movq    -16(%rbp), %r14   # ni
    cmpq    %r14, %r10
    jge     .L2_done
    movq    $0, %r11          # l = 0
.L2_l:
    movq    -40(%rbp), %r14   # nl
    cmpq    %r14, %r11
    jge     .L2_next_i
    xorpd   %xmm2, %xmm2      # accumulator = 0.0
    movq    $0, %rbx          # j = 0
.L2_j:
    movq    -24(%rbp), %r14   # nj
    cmpq    %r14, %rbx
    jge     .L2_j_done

    # tmp[i][j] = tmp[i * nj + j]
    movq    -24(%rbp), %r14   # nj
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -48(%rbp), %r14   # tmp
    movsd   (%r14, %rcx, 8), %xmm3

    # C[j][l] = C[j * nl + l]
    movq    -40(%rbp), %r14   # nl
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -72(%rbp), %r14   # C
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L2_j
.L2_j_done:

    # D[i][l] = beta * D[i][l] + accumulator
    movq    -40(%rbp), %r14   # nl
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -80(%rbp), %r14   # D
    movsd   (%r14, %rcx, 8), %xmm3
    movsd   -96(%rbp), %xmm0  # beta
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
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    ret

.size mm2, .-mm2
