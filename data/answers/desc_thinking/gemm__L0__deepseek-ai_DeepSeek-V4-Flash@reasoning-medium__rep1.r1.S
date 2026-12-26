    .text
    .globl gemm

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk,
#   xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # Store alpha and beta
    movsd   %xmm0, -8(%rbp)    # alpha
    movsd   %xmm1, -16(%rbp)   # beta

    # Save integer arguments
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %rbx          # C
    movq    %r8,  %r15          # A
    movq    %r9,  %r11          # B

    xorq    %r10, %r10          # i = 0

.Louter_i:
    cmpq    %r12, %r10
    jge     .Ldone

    # C_row = C + i * nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx, %rax, 8), %rdi

    # A_row = A + i * nk
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r15, %rax, 8), %rsi

    # ---------- scale C_row by beta ----------
    # Offset for the vector part
    xorq    %rcx, %rcx
    movq    %r13, %rax
    shrq    $2, %rax
    shlq    $5, %rax             # byte_count_vec = 4 * 8 * (nj/4)

    testq   %rax, %rax
    jz      .Lscale_tail

    vbroadcastsd -16(%rbp), %ymm2   # ymm2 = beta, replicated

.Lscale_vec:
    cmpq    %rax, %rcx
    jge     .Lscale_vec_done
    vmovupd (%rdi, %rcx), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rcx)
    addq    $32, %rcx
    jmp     .Lscale_vec

.Lscale_vec_done:
    # Tail scalar part
.Lscale_tail:
    movq    %r13, %rdx
    andq    $3, %rdx              # tail_count = nj % 4
    testq   %rdx, %rdx
    jz      .Lscale_done

    leaq    (%rax,%rdx,8), %rdx   # end_offset = byte_count_vec + tail_count*8
.Lscale_tail_loop:
    cmpq    %rdx, %rcx
    jge     .Lscale_done
    movsd   (%rdi, %rcx), %xmm0
    mulsd   -16(%rbp), %xmm0
    movsd   %xmm0, (%rdi, %rcx)
    addq    $8, %rcx
    jmp     .Lscale_tail_loop

.Lscale_done:

    # ---------- k loop: C_row += alpha * A_row[k] * B[k][*] ----------
    xorq    %rdx, %rdx            # k = 0
.Lk_loop:
    cmpq    %r14, %rdx
    jge     .Lk_done

    # a = alpha * A_row[k]
    movsd   (%rsi, %rdx, 8), %xmm3
    mulsd   -8(%rbp), %xmm3
    vbroadcastsd %xmm3, %ymm2     # ymm2 = {a, a, a, a}

    # B_row = B + k * nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax, 8), %rcx

    # Vector j loop (4 doubles at a time)
    xorq    %r8, %r8              # byte offset
    movq    %r13, %rax
    shrq    $2, %rax
    shlq    $5, %rax              # byte_count_vec

    testq   %rax, %rax
    jz      .Lk_j_tail

.Lk_j_vec:
    cmpq    %rax, %r8
    jge     .Lk_j_vec_done
    vmovupd (%rdi, %r8), %ymm0    # C
    vmovupd (%rcx, %r8), %ymm1    # B
    vmulpd  %ymm2, %ymm1, %ymm1   # B * a
    vaddpd  %ymm1, %ymm0, %ymm0   # C += B * a
    vmovupd %ymm0, (%rdi, %r8)
    addq    $32, %r8
    jmp     .Lk_j_vec

.Lk_j_vec_done:
    # Tail scalar j loop
.Lk_j_tail:
    movq    %r13, %r9
    andq    $3, %r9               # tail_count = nj % 4
    testq   %r9, %r9
    jz      .Lk_cont

    leaq    (%rax,%r9,8), %r9     # end_offset = byte_count_vec + tail_count*8
.Lk_j_tail_loop:
    cmpq    %r9, %r8
    jge     .Lk_cont
    movsd   (%rdi, %r8), %xmm0    # C
    movsd   (%rcx, %r8), %xmm1    # B
    mulsd   %xmm2, %xmm1          # B * a (xmm2 contains the scalar a)
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi, %r8)
    addq    $8, %r8
    jmp     .Lk_j_tail_loop

.Lk_cont:
    incq    %rdx                  # k++
    jmp     .Lk_loop
.Lk_done:

    incq    %r10                  # i++
    jmp     .Louter_i

.Ldone:
    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
