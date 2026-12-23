    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    # System V: rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8, %r8               # i = 0
.Louter:
    cmp     %rdi, %r8
    jge     .Ldone                  # if i >= n, done

    # y[i] = 0.0
    xorpd   %xmm0, %xmm0
    # We'll accumulate in xmm0 across j
    xor     %r9, %r9               # j = 0
    # row offset: i * n  (use r10 = i * n)
    mov     %r8, %r10
    imul    %rdi, %r10             # r10 = i * n

.Linner:
    cmp     %r8, %r9
    jg      .Lstore                 # if j > i, exit inner loop

    # index = i*n + j  →  r11
    lea     (%r10, %r9), %r11       # r11 = i*n + j

    # Load L[i*n + j] double
    movsd   (%rsi, %r11, 8), %xmm1
    # Load x[j]
    movsd   (%rdx, %r9, 8), %xmm2
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r9
    jmp     .Linner

.Lstore:
    # store y[i] = xmm0
    movsd   %xmm0, (%rcx, %r8, 8)

    inc     %r8
    jmp     .Louter

.Ldone:
    ret

    .size   trmv, .-trmv
