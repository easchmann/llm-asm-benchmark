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
    # Vector part: 4 doubles at a time
    movq    %r13, %rax
    shrq    $2, %rax             # vec_count = nj / 4
    testq   %rax, %rax
    jz      .Lscale_scalar

    movsd   -16(%rbp), %xmm2
    vbroadcastsd %xmm2, %ymm2    # ymm2 = beta (repeated)
    xorq    %r8, %r8             # vector index
.Lscale_vec:
    cmpq    %rax, %r8
    jge     .Lscale_vec_done
    vmovupd (%rdi, %r8, 32), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %r8, 32)
    incq    %r8
    jmp     .Lscale_vec
.Lscale_vec_done:
    # Tail scalar part
    movq    %r13, %rcx
    andq    $3, %rcx             # tail count
    testq   %rcx, %rcx
    jz      .Lscale_done

    shlq    $2, %rax             # rax = vec_count * 4 (start index)
    xorq    %rdx, %rdx           # offset
.Lscale_tail:
    cmpq    %rcx, %rdx
    jge     .Lscale_done
    leaq    (%rax, %rdx), %r8
    movsd   (%rdi, %r8, 8), %xmm0
    mulsd   -16(%rbp), %xmm0
    movsd   %xmm0, (%rdi, %r8, 8)
    incq    %rdx
    jmp     .Lscale_tail
.Lscale_done:

    # ---------- k loop: C_row += alpha * A_row[k] * B[k][*] ----------
    xorq    %rdx, %rdx           # k = 0
.Lk_loop:
    cmpq    %r14, %rdx
    jge     .Lk_done

    # a = alpha * A_row[k]
    movsd   (%rsi, %rdx, 8), %xmm3
    mulsd   -8(%rbp), %xmm3
    vbroadcastsd %xmm3, %ymm2    # ymm2 = {a,a,a,a}

    # B_row = B + k * nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax, 8), %rcx

    # Use copies of pointers for the j loop
    movq    %rdi, %r8            # C_ptr
    movq    %rcx, %r9            # B_ptr

    # Vector j loop (4 doubles at a time)
    movq    %r13, %rax
    shrq    $2, %rax             # vec_count = nj / 4
    testq   %rax, %rax
    jz      .Lk_j_tail

    xorq    %rcx, %rcx           # vector index
.Lk_j_vec:
    cmpq    %rax, %rcx
    jge     .Lk_j_vec_done
    vmovupd (%r8, %rcx, 32), %ymm0   # C
    vmovupd (%r9, %rcx, 32), %ymm1   # B
    vfmadd231pd %ymm1, %ymm2, %ymm0  # ymm0 += B * a
    vmovupd %ymm0, (%r8, %rcx, 32)
    incq    %rcx
    jmp     .Lk_j_vec
.Lk_j_vec_done:
    # Advance pointers to the tail
    imulq   $32, %rax, %rax
    addq    %rax, %r8
    addq    %rax, %r9

.Lk_j_tail:
    # Tail scalar j loop
    movq    %r13, %rax
    andq    $3, %rax             # tail count
    testq   %rax, %rax
    jz      .Lk_cont
    xorq    %rcx, %rcx           # offset
.Lk_j_tail_loop:
    cmpq    %rax, %rcx
    jge     .Lk_cont
    movsd   (%r8, %rcx, 8), %xmm0
    movsd   (%r9, %rcx, 8), %xmm1
    vfmadd231sd %xmm1, %xmm2, %xmm0  # C += B * a
    movsd   %xmm0, (%r8, %rcx, 8)
    incq    %rcx
    jmp     .Lk_j_tail_loop

.Lk_cont:
    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    incq    %r10                 # i++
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
