    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Calling convention (System V x86-64):
#   rdi  = ni
#   rsi  = nj
#   rdx  = nk
#   rcx  = nl
#   xmm0 = alpha
#   xmm1 = beta
#   [rsp+8]  = tmp
#   [rsp+16] = A
#   [rsp+24] = B
#   [rsp+32] = C
#   [rsp+40] = D

mm2:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = ni
    movq    %rdi, %r12
    # r13 = nj
    movq    %rsi, %r13
    # r14 = nk
    movq    %rdx, %r14
    # r15 = nl
    movq    %rcx, %r15

    # Save alpha and beta in stack slots (after our pushes, rsp has moved by 48)
    # Original [rsp+8] is now at [rsp+56], etc.
    # We'll use [rsp+16] for alpha, [rsp+24] for beta
    movsd   %xmm0, 16(%rsp)
    movsd   %xmm1, 24(%rsp)

    # Load pointers from original stack
    # After 6 pushes (48 bytes), original [rsp+X] is at current [rsp+48+X]
    movq    56(%rsp), %rbx     # tmp
    movq    64(%rsp), %r8      # A
    movq    72(%rsp), %r9      # B
    movq    80(%rsp), %r10     # C
    movq    88(%rsp), %r11     # D

    # =====================================================================
    # Step 1: tmp[i][j] = alpha * (A * B)[i][j]
    # For i in 0..ni-1:
    #   For j in 0..nj-1:
    #     sum = 0
    #     For k in 0..nk-1:
    #       sum += A[i][k] * B[k][j]
    #     tmp[i][j] = alpha * sum
    # =====================================================================

    xorq    %rcx, %rcx         # i = 0
.Ls1_i:
    cmpq    %r12, %rcx
    jge     .Ls1_done_i

    # A row pointer: A + i * nk * 8
    movq    %rcx, %rax
    imulq   %r14, %rax
    salq    $3, %rax           # * 8
    leaq    0(%r8,%rax), %rsi  # rsi = &A[i][0]

    # tmp row pointer: tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    0(%rbx,%rax), %rdi # rdi = &tmp[i][0]

    xorq    %rdx, %rdx         # j = 0
.Ls1_j:
    cmpq    %r13, %rdx
    jge     .Ls1_done_j

    xorpd   %xmm0, %xmm0       # sum = 0.0

    xorq    %rax, %rax         # k = 0
.Ls1_k:
    cmpq    %r14, %rax
    jge     .Ls1_done_k

    # Load A[i][k]
    movsd   0(%rsi,%rax,8), %xmm1

    # Load B[k][j] = B + (k * nj + j) * 8
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rdx, %rcx
    salq    $3, %rcx
    movsd   0(%r9,%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Ls1_k
.Ls1_done_k:

    # Scale by alpha
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to tmp[i][j]
    movsd   %xmm0, 0(%rdi,%rdx,8)

    incq    %rdx
    jmp     .Ls1_j
.Ls1_done_j:

    incq    %rcx
    jmp     .Ls1_i
.Ls1_done_i:

    # =====================================================================
    # Step 2: D[i][j] = beta * D[i][j] + (tmp * C)[i][j]
    # For i in 0..ni-1:
    #   For j in 0..nl-1:
    #     sum = 0
    #     For m in 0..nj-1:
    #       sum += tmp[i][m] * C[m][j]
    #     D[i][j] = beta * D[i][j] + sum
    # =====================================================================

    xorq    %rcx, %rcx         # i = 0
.Ls2_i:
    cmpq    %r12, %rcx
    jge     .Ls2_done_i

    # tmp row pointer: tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    0(%rbx,%rax), %rsi  # rsi = &tmp[i][0]

    # D row pointer: D + i * nl * 8
    movq    %rcx, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    leaq    0(%r11,%rax), %rdi  # rdi = &D[i][0]

    xorq    %rdx, %rdx         # j = 0
.Ls2_j:
    cmpq    %r15, %rdx
    jge     .Ls2_done_j

    # Load beta * D[i][j]
    movsd   0(%rdi,%rdx,8), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm0       # xmm0 = beta * D[i][j]

    xorpd   %xmm2, %xmm2       # sum = 0.0

    xorq    %rax, %rax         # m = 0
.Ls2_m:
    cmpq    %r13, %rax
    jge     .Ls2_done_m

    # Load tmp[i][m]
    movsd   0(%rsi,%rax,8), %xmm3

    # Load C[m][j] = C + (m * nl + j) * 8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    salq    $3, %rcx
    movsd   0(%r10,%rcx), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rax
    jmp     .Ls2_m
.Ls2_done_m:

    # D[i][j] = beta * D[i][j] + sum
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 0(%rdi,%rdx,8)

    incq    %rdx
    jmp     .Ls2_j
.Ls2_done_j:

    incq    %rcx
    jmp     .Ls2_i
.Ls2_done_i:

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
