    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    xor     %r8, %r8              # j = 0

.L_outer:
    cmp     %rdi, %r8
    jge     .L_done

    # r11 = &A[j*n]  (base address of row j)
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r11

    # xmm0 = d = A[j*n+j]
    movsd   (%r11,%r8,8), %xmm0

    # k loop: d -= A[j*n+k]^2, k = 0 .. j-1
    xor     %rcx, %rcx
.L_k1:
    cmp     %r8, %rcx
    jge     .L_k1_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .L_k1
.L_k1_done:

    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .L_fail              # handles d <= 0 and NaN (unordered)

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    movapd  %xmm0, %xmm2           # keep d for division

    # i loop: i = j+1 .. n-1
    lea     1(%r8), %r9
.L_i_loop:
    cmp     %rdi, %r9
    jge     .L_next_j

    # r10 = &A[i*n]  (base address of row i)
    mov     %r9, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r10

    movsd   (%r10,%r8,8), %xmm0   # s = A[i*n+j]

    xor     %rcx, %rcx
.L_k2:
    cmp     %r8, %rcx
    jge     .L_k2_done
    movsd   (%r10,%rcx,8), %xmm1  # A[i*n+k]
    movsd   (%r11,%rcx,8), %xmm3  # A[j*n+k]
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .L_k2
.L_k2_done:

    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%r10,%r8,8)

    inc     %r9
    jmp     .L_i_loop

.L_next_j:
    inc     %r8
    jmp     .L_outer

.L_done:
    xor     %rax, %rax
    ret

.L_fail:
    lea     1(%r8), %rax
    ret

    .size cholesky, .-cholesky
