# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument mapping:
#   n     -> rdi        alpha -> xmm0
#   A     -> rsi        beta  -> xmm1
#   B     -> rdx        tmp   -> rcx
#   x     -> r8         y     -> r9
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
#
# Plain mul+add pairs are used (no FMA) so the rounding per element matches
# the C reference exactly.
# ---------------------------------------------------------------------------

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        push    %rbx                    # callee-saved registers we use
        push    %r14

        mov     %rdi, %r14              # r14 = n (kept across both loops)
        mov     %r8,  %rbx              # rbx = x (base pointer, restored each row)
        mov     %rsi, %r10              # r10 = &A[i*n]      (starts at row 0)
        mov     %rdx, %r11              # r11 = &B[i*n]      (starts at row 0)
        # rdi  = i loop counter (counts down from n) - already holds n
        # xmm0 = alpha, xmm1 = beta  (never touched afterwards)

.Lrow_loop:                             # ---- for each row i ----
        vxorpd  %xmm4, %xmm4, %xmm4     # xmm4 = tmp accumulator  = 0.0
        vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = y accumulator   = 0.0
        mov     %rbx, %r8               # r8 = &x[0]
        mov     %r14, %rdx              # rdx = j loop counter = n

.Lcol_loop:                             # ---- for j = 0 .. n-1 ----
        vmovsd  (%r8),  %xmm6           # xmm6 = x[j]
        vmovsd  (%r10), %xmm2           # xmm2 = A[i*n + j]
        vmulsd  %xmm6,  %xmm2, %xmm2    # xmm2 = A[i*n + j] * x[j]
        vaddsd  %xmm2,  %xmm4, %xmm4    # tmp_acc += ...
        vmovsd  (%r11), %xmm3           # xmm3 = B[i*n + j]
        vmulsd  %xmm6,  %xmm3, %xmm3    # xmm3 = B[i*n + j] * x[j]
        vaddsd  %xmm3,  %xmm5, %xmm5    # y_acc += ...
        add     $8, %r10                # advance A row pointer
        add     $8, %r11                # advance B row pointer
        add     $8, %r8                 # advance x pointer
        dec     %rdx
        jne     .Lcol_loop

        # y[i] = alpha * tmp[i] + beta * y[i]
        vmulsd  %xmm4, %xmm0, %xmm2     # xmm2 = alpha * tmp_acc
        vmulsd  %xmm5, %xmm1, %xmm3     # xmm3 = beta  * y_acc
        vaddsd  %xmm3, %xmm2, %xmm2     # xmm2 = alpha*tmp[i] + beta*y[i]
        vmovsd  %xmm2, (%r9)            # store y[i]
        vmovsd  %xmm4, (%rcx)           # store tmp[i] (scratch; not checked)

        add     $8, %r9                 # advance y pointer
        add     $8, %rcx                # advance tmp pointer
        # Note: r10/r11 already point at the start of the next row, since the
        # j-loop advanced them by n*8 bytes; no extra row-stride add needed.
        dec     %rdi
        jne     .Lrow_loop

        pop     %r14
        pop     %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
