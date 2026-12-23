    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Registers:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha and beta on stack
    sub     $16, %rsp
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    # r10 = nk, r11 = nj
    mov     %rdx, %r10
    mov     %rsi, %r11

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  -8(%rbp), %ymm8   # alpha
    vbroadcastsd  -16(%rbp), %ymm9  # beta

    # Loop over i (rows of C/A)
    xor     %r12, %r12              # i = 0
.Li_loop:
    cmp     %rdi, %r12
    jge     .Ldone

    # Compute row offset: i*nk for A, i*nj for C
    mov     %r12, %rax
    imul    %r10, %rax              # i*nk
    lea     (%r8,%rax,8), %r13      # A_row = A + i*nk*8

    mov     %r12, %rax
    imul    %r11, %rax              # i*nj
    lea     (%rcx,%rax,8), %r14     # C_row = C + i*nj*8

    # Loop over j (columns of C/B)
    xor     %r15, %r15              # j = 0
.Lj_loop:
    cmp     %r11, %r15
    jge     .Lnext_i

    # Compute B column offset: j*8 (pre-scaled)
    lea     (%r9,%r15,8), %rbx      # B_col = B + j*8

    # Initialize accumulator ymm0 = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Accumulate dot product of A_row and B_col
    xor     %rax, %rax              # k = 0
.Lk_loop:
    cmp     %r10, %rax
    jge     .Lend_k

    # Load a_ik and b_kj
    # b_kj = B[k*nj + j] = B_col[k*nj]
    vmovsd  (%r13,%rax,8), %xmm2    # a_ik
    # compute address for B_col[k*nj]
    mov     %rax, %rdx              # k
    imul    %r11, %rdx              # k*nj
    vmovsd  (%rbx,%rdx,8), %xmm3    # B[k*nj + j]

    vfmadd231sd %xmm2, %xmm3, %xmm0    # acc += a_ik * b_kj

    inc     %rax
    jmp     .Lk_loop

.Lend_k:
    # Load C[i][j]
    vmovsd  (%r14,%r15,8), %xmm2

    # Compute: C[i][j] = alpha * acc + beta * C[i][j]
    vmulsd  -8(%rbp), %xmm0, %xmm0    # alpha * acc
    vmulsd  -16(%rbp), %xmm2, %xmm2   # beta * C[i][j]
    vaddsd  %xmm0, %xmm2, %xmm2

    vmovsd  %xmm2, (%r14,%r15,8)      # store result

    inc     %r15
    jmp     .Lj_loop

.Lnext_i:
    inc     %r12
    jmp     .Li_loop

.Ldone:
    vzeroupper
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemm, .-gemm
