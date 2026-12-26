# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes: y[i] = alpha * (sum_j A[i][j] * x[j]) + beta * (sum_j B[i][j] * x[j])
# Row-major layout: A[i][j] is at A[i*n + j].
# tmp is not required (it is optional scratch space), so it is left unused.
#
# Register usage (System V):
#   rdi = n          xmm0 = alpha
#   xmm1 = beta      rdx  = A (base)
#   rcx  = B (base)  r8   = tmp (unused)
#   r9   = x (base)  y    = first stack argument at 8(%rsp) on entry
#
# Internals:
#   rbx = y, r12 = x, r13 = B (r13 push saves B base since rcx is reused)
#   r10 = i (outer), r11 = j (inner)
#   rax = A row pointer, rcx = B row pointer
#   xmm2 = accA, xmm3 = accB, xmm4/xmm5 = products
#
        .text
        .globl gesummv
        .align 16
gesummv:
        push    %rbx
        push    %r12
        push    %r13

        mov     32(%rsp), %rbx          # y pointer (ret addr + 3 pushes)
        mov     %r9,  %r12              # x base (r9 gets clobbered by loop use? keep safe)
        mov     %rcx, %r13              # B base (rcx is reused as B row pointer)

        xor     %r10, %r10              # i = 0

.Louter:
        # --- compute row base offsets: i * n ---
        mov     %r10, %rsi
        imul    %rdi, %rsi              # rsi = i * n (element offset)

        lea     (%rdx,%rsi,8), %rax     # rax = A + (i*n)*8  -> row i of A
        lea     (%r13,%rsi,8), %rcx     # rcx = B + (i*n)*8  -> row i of B

        pxor    %xmm2, %xmm2            # accA = 0
        pxor    %xmm3, %xmm3            # accB = 0

        xor     %r11, %r11              # j = 0

.Linner:
        movsd   (%rax,%r11,8), %xmm4    # A[i][j]
        mulsd   (%r12,%r11,8), %xmm4    #   * x[j]
        movsd   (%rcx,%r11,8), %xmm5    # B[i][j]
        mulsd   (%r12,%r11,8), %xmm5    #   * x[j]
        addsd   %xmm4, %xmm2            # accA += A[i][j]*x[j]
        addsd   %xmm5, %xmm3            # accB += B[i][j]*x[j]

        inc     %r11
        cmp     %rdi, %r11
        jb      .Linner

        # --- y[i] = alpha * accA + beta * accB ---
        mulpd   %xmm0, %xmm2            # xmm2 = alpha * accA
        mulpd   %xmm1, %xmm3            # xmm3 = beta  * accB
        addpd   %xmm3, %xmm2
        movsd   %xmm2, (%rbx,%r10,8)    # y[i] = result

        inc     %r10
        cmp     %rdi, %r10
        jb      .Louter

        pop     %r13
        pop     %r12
        pop     %rbx
        ret
