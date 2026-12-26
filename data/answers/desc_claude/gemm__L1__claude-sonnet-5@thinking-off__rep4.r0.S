# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# Layout: A is ni x nk (row stride nk), B is nk x nj (row stride nj),
# C is ni x nj (row stride nj), row-major.

    .text
    .globl gemm
    .type gemm,@function
gemm:
    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # If ni, nj, or nk == 0 ... (spec says >=1, but guard anyway cheaply)
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone
    testq   %rdx, %rdx
    jle     .Ldone

    # Broadcast alpha and beta into ymm registers
    vmovddup %xmm0, %xmm0          # xmm0 = [alpha, alpha]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [alpha x4]
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [beta x4]

    # Save alpha (scalar) and beta (scalar/broadcast) - keep ymm0/ymm1 reserved
    # We'll use:
    #   r10 = ni, r11 = nj, r12... wait we need many regs. Let's assign:
    #
    # rdi = ni (loop counter for i, down-counted or use index)
    # rsi = nj
    # rdx = nk
    # rcx = C base
    # r8  = A base
    # r9  = B base
    #
    # We'll use:
    #   r10 = i (row index)
    #   r11 = nj in bytes (nj*8) for stride computations - compute as needed
    #   r12 = pointer to current C row
    #   r13 = pointer to current A row
    #   r14 = k loop counter
    #   r15 = pointer to current B row (for given k)
    #   rbp = j loop counter / scratch

    movq    %rsi, %r11             # r11 = nj (element count)
    xorq    %r10, %r10             # r10 = i = 0

    movq    %rcx, %r12             # r12 = current C row pointer = C
    movq    %r8,  %r13             # r13 = current A row pointer = A

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ---- Step 1: C[i][j] = beta * C[i][j] for all j ----
    movq    %r11, %rbp             # rbp = nj remaining (elements)
    movq    %r12, %rax             # rax = pointer into C row

.Lscale_loop4:
    cmpq    $4, %rbp
    jl      .Lscale_tail
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    subq    $4, %rbp
    jmp     .Lscale_loop4

.Lscale_tail:
    testq   %rbp, %rbp
    jz      .Lscale_done
.Lscale_tail_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rbp
    jnz     .Lscale_tail_loop

.Lscale_done:

    # ---- Step 2: for k in 0..nk-1: C[i][j] += alpha*A[i][k]*B[k][j] ----
    xorq    %r14, %r14             # k = 0
    movq    %r9, %r15              # r15 = pointer to B row 0 initially

.Lk_loop:
    cmpq    %rdx, %r14
    jge     .Lk_done

    # scalar = alpha * A[i][k]
    vmovsd  (%r13, %r14, 8), %xmm3   # A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3       # xmm3 = alpha * A[i][k]  (scalar, low lane)
    # broadcast to ymm for vector fma
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = scalar broadcast x4

    movq    %r12, %rax             # rax = C row pointer
    movq    %r15, %rbx             # rbx = B row pointer (row k)
    movq    %r11, %rbp             # rbp = nj remaining

.Lj_loop4:
    cmpq    $4, %rbp
    jl      .Lj_tail
    vmovupd (%rax), %ymm4           # C[i][j..j+3]
    vmovupd (%rbx), %ymm5           # B[k][j..j+3]
    vfmadd231pd %ymm3, %ymm5, %ymm4  # ymm4 += ymm3 * ymm5  (scalar*B)
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    addq    $32, %rbx
    subq    $4, %rbp
    jmp     .Lj_loop4

.Lj_tail:
    testq   %rbp, %rbp
    jz      .Lj_done
.Lj_tail_loop:
    vmovsd  (%rax), %xmm4
    vmovsd  (%rbx), %xmm5
    vfmadd231sd %xmm3, %xmm5, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    addq    $8, %rbx
    decq    %rbp
    jnz     .Lj_tail_loop

.Lj_done:
    # advance B row pointer by nj elements (8*nj bytes)
    leaq    (%r15, %r11, 8), %r15
    incq    %r14
    jmp     .Lk_loop

.Lk_done:
    # advance to next row: C row += nj, A row += nk, i++
    leaq    (%r12, %r11, 8), %r12
    leaq    (%r13, %rdx, 8), %r13
    incq    %r10
    movq    %r9, %r15               # reset B row pointer to B base for next i
    jmp     .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
