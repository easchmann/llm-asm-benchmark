# ---------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B);
#
#   A : m x m, row-major, unit lower triangular.  Only A[k*m + i] with k > i
#       is used; the diagonal and the upper part are ignored.
#   B : m x n, row-major.  B is overwritten with
#
#       for i = 0 .. m-1
#           for j = 0 .. n-1
#               for k = i+1 .. m-1
#                   B[i*n+j] += A[k*m+i] * B[k*n+j]
#               B[i*n+j] *= alpha
#
# The reference loops visit i in increasing order and only read B[k*n+j] with
# k > i, i.e. rows of B that have not been touched yet.  Hence the updates can
# be done in place on the whole rows:
#
#       for i = 0 .. m-1
#           for k = i+1 .. m-1
#               row_i += A[k*m+i] * row_k        (for every j at once)
#           row_i *= alpha
#
# and the innermost loop over j walks the rows contiguously and is vectorised
# (AVX, 4 doubles / 256-bit register, with SSE-2 and scalar tails).
# All additions are still performed in ascending k, so the results are bit for
# bit those of the C code above (no FMA / no reassociation).
#
# System V AMD64 register use
#   entry : rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#   r8  = 8*n                  bytes of one row of B
#   r9  = 8*m                  bytes between A[k*m+i] and A[(k+1)*m+i]
#   rsi = B + m*8*n            one past the last row of B  (loop bound)
#   rcx = &B[i*n]              row of B being accumulated  (running)
#   rdx = &A[i*m+i]            diagonal of column i        (running)
#   rax = &A[k*m+i]            column i of A, k-loop       (temp)
#   r10 = &B[k*n]              row k of B, k-loop          (temp)
#   r11 = byte offset inside the current rows              (temp)
#   rdi = scratch: block counter / remaining bytes         (temp)
#   ymm15, xmm14, xmm13 = alpha replicated 4x / 2x / 1x
# Only caller-saved registers are used, so no stack frame is needed.
# ---------------------------------------------------------------------------

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        leaq    (,%rsi,8), %r8          # r8 = 8*n  (bytes per row of B)
        leaq    (,%rdi,8), %r9          # r9 = 8*m  (column step in A)
        imulq   %r8, %rdi               # rdi = 8*m*n
        addq    %rcx, %rdi              # rdi = B + m*n8
        movq    %rdi, %rsi              # rsi = bound used by both loops

        vbroadcastsd %xmm0, %ymm15      # alpha x 4
        vunpcklpd %xmm0, %xmm0, %xmm14  # alpha x 2
        movsd   %xmm0, %xmm13           # alpha x 1

        # rdx = &A[i*m + i],  rcx = &B[i*n + 0]
i_loop:
        cmpq    %rsi, %rcx              # all rows of B processed?
        je      done

        leaq    (%rdx,%r9), %rax        # rax = &A[(i+1)*m + i]
        leaq    (%rcx,%r8), %r10        # r10 = &B[(i+1)*n]

        # ----- k loop: row_i += A[k*m+i] * row_k ---------------------
k_loop:
        cmpq    %rsi, %r10              # k reached m ?
        je      scale_row

        vmovsd  (%rax), %xmm1           # s = A[k*m + i]
        vbroadcastsd %xmm1, %ymm2       # s x 4
        vunpcklpd %xmm1, %xmm1, %xmm4   # s x 2

        xorq    %r11, %r11              # byte offset inside the rows
        movq    %r8, %rdi
        shrq    $6, %rdi                # number of 8-double blocks = n / 8
        testq   %rdi, %rdi
        jz      k_t32
k_avx8:
        vmovupd 0(%r10,%r11), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  0(%rcx,%r11), %ymm3, %ymm3
        vmovupd %ymm3, 0(%rcx,%r11)

        vmovupd 32(%r10,%r11), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm5
        vaddpd  32(%rcx,%r11), %ymm5, %ymm5
        vmovupd %ymm5, 32(%rcx,%r11)

        addq    $64, %r11
        decq    %rdi
        jnz     k_avx8

k_t32:                                  # tail: 4 doubles at a time
        movq    %r8, %rdi
        subq    %r11, %rdi              # bytes still left
        cmpq    $32, %rdi
        jb      k_t16
        vmovupd (%r10,%r11), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  (%rcx,%r11), %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%r11)
        addq    $32, %r11
        movq    %r8, %rdi
        subq    %r11, %rdi

k_t16:                                  # tail: 2 doubles at a time
        cmpq    $16, %rdi
        jb      k_t8
        vmovupd (%r10,%r11), %xmm3
        vmulpd  %xmm3, %xmm4, %xmm3
        vaddpd  (%rcx,%r11), %xmm3, %xmm3
        vmovupd %xmm3, (%rcx,%r11)
        addq    $16, %r11
        movq    %r8, %rdi
        subq    %r11, %rdi

k_t8:                                   # tail: last double (n8 % 16 == 8)
        testq   %rdi, %rdi
        jz      k_next
        vmovsd  (%r10,%r11), %xmm3
        vmulsd  %xmm3, %xmm1, %xmm3
        vaddsd  (%rcx,%r11), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%r11)

k_next:
        addq    %r9, %rax               # next row of column i of A
        addq    %r8, %r10               # next row of B
        jmp     k_loop

        # ----- row_i *= alpha ----------------------------------------
scale_row:
        xorq    %r11, %r11
        movq    %r8, %rdi
        shrq    $6, %rdi                # n / 8 blocks of 8 doubles
        testq   %rdi, %rdi
        jz      s_t32
s_avx8:
        vmovupd 0(%rcx,%r11), %ymm3
        vmulpd  %ymm3, %ymm15, %ymm3
        vmovupd %ymm3, 0(%rcx,%r11)

        vmovupd 32(%rcx,%r11), %ymm5
        vmulpd  %ymm5, %ymm15, %ymm5
        vmovupd %ymm5, 32(%rcx,%r11)

        addq    $64, %r11
        decq    %rdi
        jnz     s_avx8

s_t32:
        movq    %r8, %rdi
        subq    %r11, %rdi
        cmpq    $32, %rdi
        jb      s_t16
        vmovupd (%rcx,%r11), %ymm3
        vmulpd  %ymm3, %ymm15, %ymm3
        vmovupd %ymm3, (%rcx,%r11)
        addq    $32, %r11
        movq    %r8, %rdi
        subq    %r11, %rdi

s_t16:
        cmpq    $16, %rdi
        jb      s_t8
        vmovupd (%rcx,%r11), %xmm3
        vmulpd  %xmm3, %xmm14, %xmm3
        vmovupd %xmm3, (%rcx,%r11)
        addq    $16, %r11
        movq    %r8, %rdi
        subq    %r11, %rdi

s_t8:
        testq   %rdi, %rdi
        jz      next_row
        vmovsd  (%rcx,%r11), %xmm3
        vmulsd  %xmm3, %xmm13, %xmm3
        vmovsd  %xmm3, (%rcx,%r11)

next_row:
        addq    %r8, %rcx               # next row of B
        leaq    8(%r9), %rdi            # 8*(m+1): A[i*m+i] -> A[(i+1)*m+(i+1)]
        addq    %rdi, %rdx
        jmp     i_loop

done:
        vzeroupper
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
