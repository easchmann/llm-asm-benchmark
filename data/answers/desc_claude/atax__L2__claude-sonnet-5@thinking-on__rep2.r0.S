.globl atax
.text
atax:
    # Arguments (SysV ABI):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # These registers are kept unchanged throughout the function.

    # ---- Step 1: y[j] = 0 for j in [0, n) ----
    pxor    %xmm0, %xmm0
    xor     %r10, %r10
.Lzero_y:
    movsd   %xmm0, (%r8,%r10,8)
    inc     %r10
    cmp     %rsi, %r10
    jl      .Lzero_y

    # ---- Step 2: tmp[i] = sum_j A[i,j] * x[j], for i in [0, m) ----
    xor     %r10, %r10
.Louter2:
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rdx,%rax,8), %r11      # r11 = &A[i*n]

    pxor    %xmm1, %xmm1             # accumulator
    xor     %rax, %rax
.Linner2:
    movsd   (%r11,%rax,8), %xmm2     # A[i,j]
    movsd   (%rcx,%rax,8), %xmm3     # x[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    inc     %rax
    cmp     %rsi, %rax
    jl      .Linner2

    movsd   %xmm1, (%r9,%r10,8)      # tmp[i] = accumulator

    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter2

    # ---- Step 3: y[j] += A[i,j] * tmp[i], for i in [0, m), j in [0, n) ----
    xor     %r10, %r10
.Louter3:
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rdx,%rax,8), %r11      # r11 = &A[i*n]

    movsd   (%r9,%r10,8), %xmm0      # tmp[i]

    xor     %rax, %rax
.Linner3:
    movsd   (%r11,%rax,8), %xmm2     # A[i,j]
    mulsd   %xmm0, %xmm2             # A[i,j] * tmp[i]
    movsd   (%r8,%rax,8), %xmm3      # y[j]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rax,8)      # y[j] += A[i,j]*tmp[i]
    inc     %rax
    cmp     %rsi, %rax
    jl      .Linner3

    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter3

    ret
