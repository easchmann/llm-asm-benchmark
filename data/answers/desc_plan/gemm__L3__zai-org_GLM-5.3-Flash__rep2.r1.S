# gemm: C = beta*C + alpha * (A * B)
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major (element (i,j) at i*cols + j)
#
# System V AMD64 entry:
#   %rdi = ni, %rsi = nj, %rdx = nk, %xmm0 = alpha, %xmm1 = beta,
#   %rcx = C, %r8 = A, %r9 = B
#
# GNU assembler, AT&T syntax, x86-64. Uses AVX (256-bit) and AVX2 broadcasts.

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    # ---- register setup ----
    mov     %rsi, %r13            # r13 = nj (column count, stride throughout)
    mov     %rdx, %r14            # r14 = nk
    mov     %r9,  %r15            # r15 = B base
    mov     %r8,  %rbx            # rbx = current A row base
    mov     %rcx, %r12            # r12 = current C row base
    mov     %r13, %rbp
    salq    $3, %rbp              # rbp = nj*8 = B/C row stride in bytes
    mov     %r14, %r8
    salq    $3, %r8               # r8 = nk*8 = A row stride in bytes
                                  # (r8 was the A pointer; already copied to rbx)

    # ---- spill scalar alpha/beta for the tail loop ----
    vmovsd  %xmm0, (%rsp)         # scalar alpha at 0(%rsp)
    vmovsd  %xmm1, 8(%rsp)        # scalar beta  at 8(%rsp)

    # ---- keep alpha/beta broadcast in ymm2/ymm3 for the whole call ----
    vbroadcastsd %xmm0, %ymm2     # ymm2 = alpha in all 4 lanes
    vbroadcastsd %xmm1, %ymm3     # ymm3 = beta  in all 4 lanes

.Li_loop:                         # one iteration handles one row i of A/C
    xor     %ecx, %ecx            # rcx = current column index j
    mov     %r13, %r10
    shr     $2, %r10              # r10 = nj / 4 full 4-column blocks
    test    %r10, %r10
    jz      .Ltail

.Lblock:                          # one block of 4 columns of row i
    vxorpd  %ymm0, %ymm0, %ymm0   # 4-lane accumulator = 0
    lea     (%r15,%rcx,8), %rdx   # rdx = &B[k=0][j0]
    mov     %rbx, %r11            # r11 = &A[i][k=0]
    mov     %r14, %rax            # rax = nk, k loop counter
.Lkvec:
    vbroadcastsd (%r11), %ymm4    # ymm4 = A[i][k] broadcast
    vmulpd  (%rdx), %ymm4, %ymm1  # A[i][k] * B[k][j0..j0+3]
    vaddpd  %ymm1, %ymm0, %ymm0   # acc += product
    add     $8, %r11              # next A element (same row)
    add     %rbp, %rdx            # next B row (same 4 columns)
    dec     %rax
    jnz     .Lkvec

    # block epilogue: C[i][j0..j0+3] = beta*C + alpha*acc
    vmulpd  %ymm2, %ymm0, %ymm0   # alpha * acc
    vmovupd (%r12,%rcx,8), %ymm1  # unaligned load of 4 C values
    vmulpd  %ymm3, %ymm1, %ymm1   # beta * C
    vaddpd  %ymm0, %ymm1, %ymm1   # beta*C + alpha*acc
    vmovupd %ymm1, (%r12,%rcx,8)

    add     $4, %rcx              # next block
    dec     %r10
    jnz     .Lblock

.Ltail:                           # remaining 0..3 columns, scalar
    cmp     %r13, %rcx
    jae     .Lrow_done            # nj was a multiple of 4: nothing left
    vxorps  %xmm5, %xmm5, %xmm5   # scalar accumulator = 0
    mov     %r14, %rax            # k counter
    lea     (%r15,%rcx,8), %rdx   # rdx = &B[k=0][j]
    mov     %rbx, %r11            # r11 = &A[i][k=0]
.Lksc:
    vmovsd  (%r11), %xmm0         # A[i][k]
    vmulsd  (%rdx), %xmm0, %xmm0  # * B[k][j]
    vaddsd  %xmm0, %xmm5, %xmm5   # acc += product
    add     $8, %r11
    add     %rbp, %rdx
    dec     %rax
    jnz     .Lksc

    # scalar epilogue: C[i][j] = beta*C + alpha*acc
    vmulsd  (%rsp), %xmm5, %xmm5  # alpha * acc
    vmovsd  (%r12,%rcx,8), %xmm0
    vmulsd  8(%rsp), %xmm0, %xmm0 # beta * C
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rcx,8)

    inc     %rcx
    jmp     .Ltail

.Lrow_done:
    add     %r8, %rbx             # advance A row base by nk*8
    add     %rbp, %r12            # advance C row base by nj*8
    dec     %rdi
    jnz     .Li_loop

    vzeroupper
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   gemm, .-gemm
