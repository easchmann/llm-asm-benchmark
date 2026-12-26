    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 calling convention:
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

    # Spill all arguments to stack for safe access later
    subq    $72, %rsp
    movq    %rdi,  0(%rsp)      # ni
    movq    %rsi,  8(%rsp)      # nj
    movq    %rdx, 16(%rsp)      # nk
    movsd   %xmm0, 24(%rsp)     # alpha
    movsd   %xmm1, 32(%rsp)     # beta
    movq    %rcx, 40(%rsp)      # C
    movq    %r8,  48(%rsp)      # A
    movq    %r9,  56(%rsp)      # B

    # Loop variables allocated in callee-saved registers:
    #   r12 = i   (nested loop counters)
    #   r13 = j
    #   r14 = k
    #   r15 = temp / pointers inside loops
    #   rbx = temp / pointers inside loops

    # ---------------------------------------------------------
    # Phase 1: C = beta * C
    # ---------------------------------------------------------
    movsd   32(%rsp), %xmm0     # xmm0 = beta
    movsd   .Lone(%rip), %xmm1
    ucomisd %xmm0, %xmm1        # compare beta to 1.0
    je      .Lmain_start        # skip scaling if beta == 1.0

    # count = ni * nj
    movq    0(%rsp), %rax
    imulq   8(%rsp), %rax       # rax = ni * nj
    movq    40(%rsp), %rbx      # rbx = C pointer

    # Broadcast beta to both lanes of xmm2
    movsd   %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    movq    %rax, %rcx
    shrq    $1, %rcx            # number of 2-element chunks
    jz      .Lscal_tail

.Lscal_vec:
    movupd  (%rbx), %xmm3
    mulpd   %xmm2, %xmm3
    movupd  %xmm3, (%rbx)
    addq    $16, %rbx
    decq    %rcx
    jnz     .Lscal_vec

.Lscal_tail:
    testq   $1, %rax
    jz      .Lmain_start

    movsd   (%rbx), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%rbx)

    # ---------------------------------------------------------
    # Phase 2: C += alpha * (A * B)
    # ---------------------------------------------------------
.Lmain_start:
    xorq    %r12, %r12          # i = 0

.Louter_i:
    movq    %r12, %rax
    cmpq    0(%rsp), %rax       # compare i vs ni
    jge     .Lmain_done

    # C_row_base = C + i * nj * 8
    movq    %r12, %rax
    imulq   8(%rsp), %rax       # i * nj
    leaq    (,%rax,8), %rax     # * 8
    addq    40(%rsp), %rax      # + C
    movq    %rax, 64(%rsp)      # store C_row_base

    # A_row_base = A + i * nk * 8
    movq    %r12, %rax
    imulq   16(%rsp), %rax      # i * nk
    leaq    (,%rax,8), %rax     # * 8
    addq    48(%rsp), %rax      # + A
    movq    %rax, %r15          # r15 = A_row_base

    xorq    %r13, %r13          # j = 0

.Lmid_j:
    movq    %r13, %rax
    cmpq    8(%rsp), %rax       # compare j vs nj
    jge     .Louter_i_next

    # Set up for dot product
    # rsi = B base pointer walking through column j (stride nj)
    movq    %r13, %rax
    leaq    (,%rax,8), %rax     # j * 8
    addq    56(%rsp), %rax      # + B
    movq    %rax, %rbx          # rbx = &B[0][j]

    xorpd   %xmm0, %xmm0        # acc = 0.0

    xorq    %r14, %r14          # k = 0

.Linner_k:
    movq    %r14, %rax
    cmpq    16(%rsp), %rax      # compare k vs nk
    jge     .Linner_k_done

    # load A[i][k]
    movq    %r14, %rax
    leaq    (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm1

    # load B[k][j]
    movsd   (%rbx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # rbx += nj * 8
    movq    8(%rsp), %rax
    leaq    (,%rax,8), %rax
    addq    %rax, %rbx

    incq    %r14
    jmp     .Linner_k

.Linner_k_done:
    # C[index] += alpha * acc
    movsd   24(%rsp), %xmm3     # alpha
    mulsd   %xmm3, %xmm0

    movq    %r13, %rax
    leaq    (,%rax,8), %rax     # j * 8
    movq    64(%rsp), %rcx      # C_row_base
    addq    %rcx, %rax          # rax = &C[i][j]

    movsd   (%rax), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rax)

    incq    %r13
    jmp     .Lmid_j

.Louter_i_next:
    incq    %r12
    jmp     .Louter_i

.Lmain_done:
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lone:
    .double 1.0
