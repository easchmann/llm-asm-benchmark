# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# for each row i:
#     tmp[i] = sum_j A[i*n+j] * x[j]
#     yB     = sum_j B[i*n+j] * x[j]
#     y[i]   = alpha * tmp[i] + beta * yB
#
# System V AMD64:
#   rdi = n          xmm0 = alpha
#   rsi = A          xmm1 = beta
#   rdx = B          rcx  = tmp
#   r8  = x          r9   = y

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        mov     %rdi, %r10              # r10 = n (row length, kept for the whole run)
                                        # rdi = remaining row counter

.row_loop:
        xor     %rax, %rax              # rax = j (column index)
        vxorpd  %xmm2, %xmm2, %xmm2     # accumulator for sum(A[i][:] * x[:])
        vxorpd  %xmm3, %xmm3, %xmm3     # accumulator for sum(B[i][:] * x[:])

        # ---- vectorized main loop: 4 doubles per iteration (YMM, AVX) ----
.vec_loop:
        mov     %r10, %r11
        sub     %rax, %r11              # r11 = n - j
        cmp     $4, %r11
        jl      .tail_check

        vmovupd (%rsi,%rax,8), %ymm4    # A[i][j..j+3]
        vmovupd (%r8,%rax,8),  %ymm5    # x[j..j+3]
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2     # accA += A*x

        vmovupd (%rdx,%rax,8), %ymm6    # B[i][j..j+3]
        vmulpd  %ymm5, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3     # accB += B*x

        add     $4, %rax
        jmp     .vec_loop

        # ---- scalar tail for the remaining 0..3 elements ----
.tail_check:
        cmp     %r10, %rax
        jge     .reduce
.tail_loop:
        vmovsd  (%rsi,%rax,8), %xmm4    # A[i][j]
        vmulsd  (%r8,%rax,8),  %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     # accA += A[i][j]*x[j]

        vmovsd  (%rdx,%rax,8), %xmm5    # B[i][j]
        vmulsd  (%r8,%rax,8),  %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     # accB += B[i][j]*x[j]

        inc     %rax
        cmp     %r10, %rax
        jl      .tail_loop

        # ---- horizontal reduction of the 4-lane accumulators ----
.reduce:
        vextractf128 $1, %ymm2, %xmm4   # xmm4 = {a2, a3}
        vaddpd  %xmm4, %xmm2, %xmm2     # xmm2 = {a0+a2, a1+a3}
        vunpckhpd %xmm2, %xmm2, %xmm4   # xmm4[63:0] = a1+a3
        vaddsd  %xmm4, %xmm2, %xmm2     # xmm2[63:0] = sum(A row * x)

        vextractf128 $1, %ymm3, %xmm5   # xmm5 = {b2, b3}
        vaddpd  %xmm5, %xmm3, %xmm3     # xmm3 = {b0+b2, b1+b3}
        vunpckhpd %xmm3, %xmm3, %xmm5   # xmm5[63:0] = b1+b3
        vaddsd  %xmm5, %xmm3, %xmm3     # xmm3[63:0] = sum(B row * x)

        # ---- finalize: tmp[i] = accA ; y[i] = alpha*accA + beta*accB ----
        vmovsd  %xmm2, (%rcx)           # tmp[i]

        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
        vmulsd  %xmm1, %xmm3, %xmm3     # beta  * accB
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)            # y[i]

        # ---- advance row-relative pointers ----
        lea     (%rsi,%r10,8), %rsi     # A += n      (next row)
        lea     (%rdx,%r10,8), %rdx     # B += n      (next row)
        add     $8, %rcx                # tmp++
        add     $8, %r9                 # y++
        dec     %rdi
        jnz     .row_loop

        ret

        .size   gesummv, . - gesummv
