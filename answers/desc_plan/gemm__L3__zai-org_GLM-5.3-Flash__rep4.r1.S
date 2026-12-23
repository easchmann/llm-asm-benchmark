# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = alpha * sum_k A[i][k]*B[k][j] + beta * C[i][j]
#
# All matrices row-major: element (i,j) of a matrix with c columns is at
# index i*c + j.  Vectorization axis is j (contiguous for B rows and C rows);
# A[i][k] is broadcast from a scalar load.  Plain AVX (simply AVX2 for the
# vpbroadcastq register broadcasts); no FMA, no AVX-512.  Tail columns are
# handled one at a time with scalar SSE2.

    .text
    .globl gemm
gemm:
    # Prologue: 6 pushes -> rsp stays 16-byte aligned relative to entry.
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Relocate arguments.
    # Integer args: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9
    # SSE args:     alpha=xmm0, beta=xmm1
    mov     %r9,  %r13              # r13 = B (base, constant)
    mov     %r8,  %r12              # r12 = A, current row pointer
    mov     %rcx, %r14              # r14 = C, current row pointer
    mov     %rdx, %r9               # r9  = nk (k-loop limit)
    mov     %rdx, %rbx
    shl     $3,   %rbx              # rbx = 8*nk  (byte row stride of A)
    mov     %rsi, %r15
    shl     $3,   %r15              # r15 = 8*nj  (byte row stride of B and C)
    mov     %rsi, %rax
    and     $3,   %rax              # rax = nj & 3 (number of tail columns)
    mov     %rax, %rsi              # rsi = tail column count (kept for clarity)
    shl     $3,   %rax              # rax = 8 * (nj & 3)
    mov     %r15, %r10
    sub     %rax, %r10              # r10 = (nj - (nj&3)) * 8 : main j-loop limit

    # Broadcast alpha and beta to all four lanes of ymm / ymm1.
    # xmm0 / xmm1 remain intact (scalar alpha / beta) for the scalar tail.
    vpbroadcastq %xmm0, %ymm0        # ymm0 = alpha in every lane
    vpbroadcastq %xmm1, %ymm1        # ymm1 = beta in every lane

    xor     %rbp, %rbp              # i = 0 (outer loop counter)
.Li_loop:
    cmp     %rdi, %rbp              # i < ni ?
    jge     .Ldone

    xor     %rcx, %rcx              # rcx = j*8, byte offset within the row
.Lj_block_loop:
    cmp     %r10, %rcx              # main loop over 4-column blocks
    jge     .Ltail_check

    # ---- one 4-column block: ymm2 = sum_k A[i][k] * B[k][j..j+3] ----
    lea     (%r13,%rcx), %r11       # r11 = B + j*8 ; walks down, stride 8*nj
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator = 0
    xor     %rdx, %rdx              # k = 0
.Lk_loop:
    vbroadcastsd (%r12,%rdx,8), %ymm3   # ymm3 = A[i][k] in all lanes
    vmovupd (%r11), %ymm4               # ymm4 = B[k][j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm4         # ymm4 = A[i][k] * B[k][j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2         # accumulate
    add     %r15, %r11                  # next B row
    inc     %rdx
    cmp     %r9, %rdx
    jl      .Lk_loop

    # ---- scale and store: C[i][j..j+3] = alpha*sum + beta*C[i][j..j+3] ----
    vmovupd (%r14,%rcx), %ymm5          # load current C block
    vmulpd  %ymm2, %ymm0, %ymm4         # alpha * (A*B)
    vmulpd  %ymm5, %ymm1, %ymm5         # beta * C
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx)          # store back (unaligned is fine)

    add     $32, %rcx                   # next block: j += 4 columns
    jmp     .Lj_block_loop

.Ltail_check:
.Lt_loop:
    cmp     %r15, %rcx                  # tail loop: while rcx < 8*nj
    jge     .Lrow_done

    # ---- one scalar column: xmm3 = sum_k A[i][k] * B[k][j] ----
    lea     (%r13,%rcx), %r11           # r11 = B + j*8
    vxorpd  %xmm3, %xmm3, %xmm3         # accumulator = 0
    xor     %rdx, %rdx                  # k = 0
.Ltk_loop:
    movsd   (%r12,%rdx,8), %xmm2        # xmm2 = A[i][k]
    mulsd   (%r11), %xmm2               # xmm2 = A[i][k] * B[k][j]
    addsd   %xmm2, %xmm3                # accumulate
    add     %r15, %r11                  # next B row
    inc     %rdx
    cmp     %r9, %rdx
    jl      .Ltk_loop

    # ---- scale and store: C[i][j] = alpha*sum + beta*C[i][j] ----
    movsd   (%r14,%rcx), %xmm4          # load current C element
    mulsd   %xmm1, %xmm4                # beta * C
    mulsd   %xmm0, %xmm3                # alpha * sum
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r14,%rcx)          # store back

    add     $8, %rcx                    # next column
    jmp     .Lt_loop

.Lrow_done:
    add     %rbx, %r12                  # advance A to the next row
    add     %r15, %r14                  # advance C to the next row
    inc     %rbp
    jmp     .Li_loop

.Ldone:
    vzeroupper                          # clear upper YMM state before returning
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12                        # (this pop was missing before -> stack corruption)
    pop     %rbx
    pop     %rbp
    ret
