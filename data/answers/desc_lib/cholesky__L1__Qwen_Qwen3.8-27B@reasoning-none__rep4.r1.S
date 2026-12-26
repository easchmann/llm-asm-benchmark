    .text
    .globl cholesky
    .p2align 4

cholesky:
    # rdi = n, rsi = A
    mov     r14, rdi          # r14 = n
    mov     r15, rsi          # r15 = A pointer

    xor     r12, r12          # j = 0

.Lloop_j:
    cmp     r12, r14
    jae     .Ldone

    # j = r12
    # Compute row_j_base = A + j*n
    mov     rax, r12
    imul    rax, r14
    add     rax, r15
    mov     r13, rax          # r13 = A + j*n (row j base)

    # addr of A[j][j] = r13 + j*8 (each element is 8 bytes)
    lea     r11, [r13 + r12*8]
    movsd   xmm0, [r11]       # xmm0 = A[j][j]

    # sum_sq = sum_{k=0}^{j-1} A[j][k]^2
    xorps   xmm1, xmm1
    xor     r8, r8
.Lsq_loop:
    cmp     r8, r12
    jae     .Lsq_done
    lea     r10, [r13 + r8*8]
    movsd   xmm2, [r10]
    mulsd   xmm2, xmm2
    addsd   xmm1, xmm2
    inc     r8
    jmp     .Lsq_loop
.Lsq_done:
    subsd   xmm0, xmm1        # xmm0 = d = A[j][j] - sum_sq

    # if d <= 0, return j+1
    xorps   xmm1, xmm1
    ucomisd xmm0, xmm1
    jbe     .Lfail

    # A[j][j] = sqrt(d)
    sqrtsd  xmm0, xmm0
    movsd   [r11], xmm0
    movsd   xmm3, xmm0        # xmm3 = A[j][j] (for division)

    # i-loop: i = j+1 to n-1
    mov     r8, r12
    add     r8, 1
.Li_loop:
    cmp     r8, r14
    jae     .Li_done

    # i = r8
    # row_i_base = A + i*n
    mov     rax, r8
    imul    rax, r14
    add     rax, r15
    mov     r10, rax          # r10 = A + i*n (row i base)

    # Load A[i][j] at offset i*n + j
    lea     rax, [r10 + r12*8]
    movsd   xmm0, [rax]       # xmm0 = A[i][j]

    # dot = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    xorps   xmm1, xmm1
    xor     r9, r9
.Ldot_loop:
    cmp     r9, r12
    jae     .Ldot_done
    # A[i][k] at r10 + k*8
    # A[j][k] at r13 + k*8
    lea     rax, [r10 + r9*8]
    movsd   xmm2, [rax]
    lea     rax, [r13 + r9*8]
    movsd   xmm4, [rax]
    mulsd   xmm2, xmm4
    addsd   xmm1, xmm2
    inc     r9
    jmp     .Ldot_loop
.Ldot_done:
    # A[i][j] = (A[i][j] - dot) / A[j][j]
    subsd   xmm0, xmm1        # xmm0 = A[i][j] - dot
    divsd   xmm0, xmm3        # xmm0 = (A[i][j] - dot) / A[j][j]
    movsd   [r10 + r12*8], xmm0  # store A[i][j]

    inc     r8
    jmp     .Li_loop
.Li_done:
    inc     r12
    jmp     .Lloop_j

.Lfail:
    mov     rax, r12
    add     rax, 1
    ret

.Ldone:
    xor     eax, eax
    ret

    .size cholesky, .-cholesky
