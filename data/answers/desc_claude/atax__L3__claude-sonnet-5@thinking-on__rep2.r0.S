    .section .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # ---- zero out y[0..n-1] ----
    xorps   %xmm0, %xmm0
    xor     %r10, %r10
.Lzero_y:
    cmp     %rsi, %r10
    jge     .Lzero_done
    movsd   %xmm0, (%r8,%r10,8)
    inc     %r10
    jmp     .Lzero_y
.Lzero_done:

    # ---- tmp = A * x ----
    xor     %r10, %r10            # i = 0
.Louter1:
    cmp     %rdi, %r10
    jge     .Louter1_done

    mov     %r10, %rax
    imul    %rsi, %rax            # rax = i*n
    lea     (%rdx,%rax,8), %r11   # r11 = &A[i*n]

    xorps   %xmm0, %xmm0          # accumulator
    xor     %rax, %rax            # j = 0
.Linner1:
    cmp     %rsi, %rax
    jge     .Linner1_done
    movsd   (%r11,%rax,8), %xmm1  # A[i][j]
    movsd   (%rcx,%rax,8), %xmm2  # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Linner1
.Linner1_done:
    movsd   %xmm0, (%r9,%r10,8)   # tmp[i] = sum
    inc     %r10
    jmp     .Louter1
.Louter1_done:

    # ---- y = A^T * tmp ----
    xor     %r10, %r10            # i = 0
.Louter2:
    cmp     %rdi, %r10
    jge     .Louter2_done

    mov     %r10, %rax
    imul    %rsi, %rax            # rax = i*n
    lea     (%rdx,%rax,8), %r11   # r11 = &A[i*n]

    movsd   (%r9,%r10,8), %xmm3   # t = tmp[i]

    xor     %rax, %rax            # j = 0
.Linner2:
    cmp     %rsi, %rax
    jge     .Linner2_done
    movsd   (%r11,%rax,8), %xmm1  # A[i][j]
    mulsd   %xmm3, %xmm1          # A[i][j] * t
    movsd   (%r8,%rax,8), %xmm2   # y[j]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rax,8)   # y[j] += A[i][j]*t
    inc     %rax
    jmp     .Linner2
.Linner2_done:
    inc     %r10
    jmp     .Louter2
.Louter2_done:

    ret

    .size atax, .-atax
