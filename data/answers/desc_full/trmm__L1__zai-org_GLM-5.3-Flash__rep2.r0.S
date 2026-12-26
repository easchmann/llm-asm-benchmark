# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# A is m x m unit lower triangular (row-major), B is m x n (row-major).
# Only A[k][i] with k > i are read.
#
# System V AMD64: m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx

    .text
    .globl trmm
    .align 16
trmm:
    # ymm15 = alpha broadcast to all lanes (odd lanes unused in scalar part)
    vbroadcastsd    ymm15, xmm0

    xorl            %r8d, %r8d          # i = 0
.Lrow_loop:
    # r11 = B + i*n  (row base of B)
    movq            %r8, %rax
    imulq           %rsi, %rax
    leaq            (%rcx,%rax,8), %r11

    xorl            %r10d, %r10d        # j = 0

.Lcol_loop:
    # process 4 columns at a time while j + 4 <= n
    leaq            4(%r10), %rax
    cmpq            %rsi, %rax
    ja              .Ltail

    vmovupd         (%r11,%r10,8), %ymm0        # acc = B[i][j .. j+3]
    leaq            1(%r8), %r9                 # k = i + 1

.Lk_loop:
    cmpq            %rdi, %r9
    jae             .Lk_done

    # rax = k*m + i  -> address of A[k][i]
    movq            %r9, %rax
    imulq           %rdi, %rax
    addq            %r8, %rax
    vbroadcastsd    (%rdx,%rax,8), %ymm1        # all lanes = A[k][i]

    # rax = k*n + j  -> address of B[k][j]
    movq            %r9, %rax
    imulq           %rsi, %rax
    addq            %r10, %rax
    vmulpd          (%rcx,%rax,8), %ymm1, %ymm2 # A[k][i] * B[k][j..j+3]
    vaddpd          %ymm2, %ymm0, %ymm0

    incq            %r9
    jmp             .Lk_loop

.Lk_done:
    vmulpd          %ymm15, %ymm0, %ymm0        # acc *= alpha
    vmovupd         %ymm0, (%r11,%r10,8)        # store back to B[i][j..j+3]
    addq            $4, %r10
    jmp             .Lcol_loop

.Ltail:
    # remaining columns one at a time (scalar)
    cmpq            %rsi, %r10
    jae             .Lnext_row

    vmovsd          (%r11,%r10,8), %xmm1        # acc = B[i][j]
    leaq            1(%r8), %r9                 # k = i + 1

.Ltk_loop:
    cmpq            %rdi, %r9
    jae             .Ltk_done

    # rax = k*m + i
    movq            %r9, %rax
    imulq           %rdi, %rax
    addq            %r8, %rax
    vmovsd          (%rdx,%rax,8), %xmm2        # A[k][i]

    # rax = k*n + j
    movq            %r9, %rax
    imulq           %rsi, %rax
    addq            %r10, %rax
    vmulsd          (%rcx,%rax,8), %xmm2, %xmm3 # A[k][i] * B[k][j]
    vaddsd          %xmm3, %xmm1, %xmm1

    incq            %r9
    jmp             .Ltk_loop

.Ltk_done:
    vmulsd          %xmm0, %xmm1, %xmm1         # acc *= alpha
    vmovsd          %xmm1, (%r11,%r10,8)
    incq            %r10
    jmp             .Ltail

.Lnext_row:
    incq            %r8
    cmpq            %rdi, %r8
    jb              .Lrow_loop

    vzeroupper
    ret
