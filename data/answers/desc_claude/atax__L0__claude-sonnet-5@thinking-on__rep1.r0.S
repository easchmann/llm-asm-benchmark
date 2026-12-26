    .text
    .globl atax
    .type atax, @function

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    push    %r12

    # ---- y[j] = 0.0 for j in [0, n) ----
    pxor    %xmm0, %xmm0
    xor     %rax, %rax
.Lzero_loop:
    cmp     %rsi, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_loop
.Lzero_done:

    # ---- outer loop over i ----
    xor     %r10, %r10            # r10 = i
.Louter:
    cmp     %rdi, %r10
    jge     .Lend

    # row pointer: r11 = A + i*n*8
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rdx,%rax,8), %r11

    # ---- dot = sum_j A[i,j]*x[j] ----
    pxor    %xmm1, %xmm1
    xor     %r12, %r12            # j
.Ldot_loop:
    cmp     %rsi, %r12
    jge     .Ldot_done
    movsd   (%r11,%r12,8), %xmm2
    movsd   (%rcx,%r12,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    inc     %r12
    jmp     .Ldot_loop
.Ldot_done:
    movsd   %xmm1, (%r9,%r10,8)   # tmp[i] = dot

    # ---- y[j] += A[i,j]*tmp[i] ----
    xor     %r12, %r12
.Lupd_loop:
    cmp     %rsi, %r12
    jge     .Lupd_done
    movsd   (%r11,%r12,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r8,%r12,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%r12,8)
    inc     %r12
    jmp     .Lupd_loop
.Lupd_done:

    inc     %r10
    jmp     .Louter

.Lend:
    pop     %r12
    ret

    .size atax, .-atax
