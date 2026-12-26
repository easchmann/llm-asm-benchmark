    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    xor     r8, r8              # j = 0

.L_outer:
    cmp     r8, rdi
    jge     .L_done

    # r11 = &A[j*n]  (base address of row j)
    mov     rax, r8
    imul    rax, rdi
    lea     r11, [rsi + rax*8]

    # xmm0 = d = A[j*n+j]
    movsd   xmm0, [r11 + r8*8]

    # k loop: d -= A[j*n+k]^2, k = 0 .. j-1
    xor     rcx, rcx
.L_k1:
    cmp     rcx, r8
    jge     .L_k1_done
    movsd   xmm1, [r11 + rcx*8]
    mulsd   xmm1, xmm1
    subsd   xmm0, xmm1
    inc     rcx
    jmp     .L_k1
.L_k1_done:

    pxor    xmm1, xmm1
    comisd  xmm0, xmm1
    jbe     .L_fail              # handles d <= 0 and NaN (unordered)

    sqrtsd  xmm0, xmm0
    movsd   [r11 + r8*8], xmm0
    movapd  xmm2, xmm0           # keep d for division

    # i loop: i = j+1 .. n-1
    lea     r9, [r8 + 1]
.L_i_loop:
    cmp     r9, rdi
    jge     .L_next_j

    # r10 = &A[i*n]  (base address of row i)
    mov     rax, r9
    imul    rax, rdi
    lea     r10, [rsi + rax*8]

    movsd   xmm0, [r10 + r8*8]   # s = A[i*n+j]

    xor     rcx, rcx
.L_k2:
    cmp     rcx, r8
    jge     .L_k2_done
    movsd   xmm1, [r10 + rcx*8]  # A[i*n+k]
    movsd   xmm3, [r11 + rcx*8]  # A[j*n+k]
    mulsd   xmm1, xmm3
    subsd   xmm0, xmm1
    inc     rcx
    jmp     .L_k2
.L_k2_done:

    divsd   xmm0, xmm2
    movsd   [r10 + r8*8], xmm0

    inc     r9
    jmp     .L_i_loop

.L_next_j:
    inc     r8
    jmp     .L_outer

.L_done:
    xor     rax, rax
    ret

.L_fail:
    lea     rax, [r8 + 1]
    ret

    .size cholesky, .-cholesky
