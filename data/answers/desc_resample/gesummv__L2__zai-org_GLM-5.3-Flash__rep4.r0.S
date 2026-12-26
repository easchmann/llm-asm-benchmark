# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha * A * x + beta * B * x for an n x n system.
#
# System V AMD64 argument registers:
#   n     -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A     -> rsi
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
#
# Registers used (all caller-saved, no frame needed):
#   r10 : outer-loop row counter
#   r11 : inner-loop column index j
#   rax : holds 8*n (byte stride between matrix rows)
#   xmm5: A-row accumulator, then reused for final y element
#   xmm2: B-row accumulator
#   xmm3/xmm6: temporaries in inner loops
#
        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        # rax = 8*n : byte offset between consecutive rows of A/B
        mov     rax, rdi
        sal     rax, 3
        mov     r10, rdi               # r10 = rows remaining

.Li:    # ---- for each row i ----
        # tmp[i] = sum_j A[i][j] * x[j]   (strict in-order accumulation)
        xorpd   xmm5, xmm5             # acc = 0.0
        xor     r11d, r11d             # j = 0
.LjA:
        movsd   xmm3, [rsi + r11*8]    # A[i][j]
        mulsd   xmm3, [r8 + r11*8]    # A[i][j] * x[j]
        addsd   xmm5, xmm3             # acc += product
        inc     r11
        cmp     r11, rdi
        jl      .LjA
        movsd   [rcx], xmm5            # tmp[i] = acc
        add     rcx, 8                 # advance tmp pointer

        # ydot = sum_j B[i][j] * x[j]   (strict in-order accumulation)
        xorpd   xmm2, xmm2             # acc = 0.0
        xor     r11d, r11d             # j = 0
.LjB:
        movsd   xmm6, [rdx + r11*8]    # B[i][j]
        mulsd   xmm6, [r8 + r11*8]    # B[i][j] * x[j]
        addsd   xmm2, xmm6             # acc += product
        inc     r11
        cmp     r11, rdi
        jl      .LjB

        # y[i] = alpha * tmp[i] + beta * ydot
        mulsd   xmm2, xmm1             # beta * ydot
        mulsd   xmm5, xmm0             # alpha * tmp[i]
        addsd   xmm5, xmm2
        movsd   [r9], xmm5             # y[i] = result
        add     r9, 8                  # advance y pointer

        # advance row bases of A and B
        add     rsi, rax
        add     rdx, rax

        dec     r10
        jne     .Li
        ret
        .size   gesummv, .-gesummv
