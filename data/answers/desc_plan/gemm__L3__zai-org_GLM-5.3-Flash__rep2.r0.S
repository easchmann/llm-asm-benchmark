# gemm: C = beta*C + alpha * (A * B)
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major (element (i,j) at i*cols + j)
#
# System V AMD64 entry:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# GNU assembler, AT&T syntax. Uses AVX (256-bit) and AVX2 scalar broadcasts.

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 80

    # ---- register setup ----
    mov     r13, rsi              # r13 = nj (column count, stride throughout)
    mov     r14, rdx              # r14 = nk
    mov     r15, r9               # r15 = B base
    mov     rbx, r8               # rbx = current A row base
    mov     r12, rcx              # r12 = current C row base
    lea     rbp, [r13*8]          # rbp = row stride in bytes of B and C (nj*8)
    lea     r8,  [r14*8]          # r8  = row stride in bytes of A (nk*8)
                                  # NOTE: A's stride is nk*8, not nj*8

    # ---- spill alpha/beta (broadcast + scalar forms) ----
    vmovsd  [rsp+64], xmm0        # scalar alpha
    vmovsd  [rsp+72], xmm1        # scalar beta
    vbroadcastsd ymm0, xmm0       # AVX2 register broadcast
    vmovupd [rsp], ymm0           # 4-lane alpha
    vbroadcastsd ymm0, xmm1
    vmovupd [rsp+32], ymm0        # 4-lane beta

    # ymm2/ymm3 keep the broadcasts for the whole call (nothing clobbers them)
    vmovupd ymm2, [rsp]           # ymm2 = alpha broadcast
    vmovupd ymm3, [rsp+32]        # ymm3 = beta broadcast

.Li_loop:                         # top of one C row (rdi = remaining row count)
    xor     ecx, ecx              # rcx = j0, column index within row
    mov     r10, r13
    shr     r10, 2                # r10 = nj / 4 full 4-column blocks
    test    r10, r10
    jz      .Ltail

.Lblock:                          # one block of 4 columns of row i
    vxorpd  ymm0, ymm0, ymm0      # ymm0 = 4-lane accumulator = 0
    lea     rdx, [r15 + rcx*8]    # rdx = &B[k=0][j0]
    mov     r11, rbx              # r11 = &A[i][k=0] for this block
    mov     rax, r14              # rax = nk, k counter
.Lkvec:
    vbroadcastsd ymm4, [r11]      # ymm4 = A[i][k] in all lanes
    vmulpd  ymm1, ymm4, [rdx]     # A[i][k] * B[k][j0..j0+3]
    vaddpd  ymm0, ymm0, ymm1      # acc += product
    add     r11, 8                # next A element (same row)
    add     rdx, rbp              # next B row (same 4 columns)
    dec     rax
    jnz     .Lkvec

    # block epilogue: C[i][j0..j0+3] = beta*C + alpha*acc
    vmulpd  ymm0, ymm0, ymm2
    vmovupd ymm1, [r12 + rcx*8]   # unaligned load of 4 C values
    vmulpd  ymm1, ymm1, ymm3
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [r12 + rcx*8], ymm1

    add     rcx, 4                # next block
    dec     r10
    jnz     .Lblock

.Ltail:                           # remaining 1..3 columns, scalar
    cmp     rcx, r13
    jae     .Lrow_done            # nj was a multiple of 4 (or blocks consumed all)
    vxorps  xmm5, xmm5, xmm5      # scalar accumulator = 0
    mov     rax, r14              # k counter
    lea     rdx, [r15 + rcx*8]    # rdx = &B[k=0][j]
    mov     r11, rbx              # r11 = &A[i][k=0]
.Lksc:
    vmovsd  xmm0, [r11]           # A[i][k]
    vmulsd  xmm0, xmm0, [rdx]     # * B[k][j]
    vaddsd  xmm5, xmm5, xmm0      # acc += product
    add     r11, 8
    add     rdx, rbp
    dec     rax
    jnz     .Lksc

    # scalar epilogue: C[i][j] = beta*C + alpha*acc
    vmulsd  xmm5, xmm5, [rsp+64]  # alpha * acc
    vmovsd  xmm0, [r12 + rcx*8]
    vmulsd  xmm0, xmm0, [rsp+72]  # beta * C
    vaddsd  xmm0, xmm0, xmm5
    vmovsd  [r12 + rcx*8], xmm0

    inc     rcx
    jmp     .Ltail

.Lrow_done:
    add     rbx, r8               # advance A row base by nk*8
    add     r12, rbp              # advance C row base by nj*8
    dec     rdi
    jnz     .Li_loop

    vzeroupper
    add     rsp, 80
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
    .size   gemm, .-gemm
