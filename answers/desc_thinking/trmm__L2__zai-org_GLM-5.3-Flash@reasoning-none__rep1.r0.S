# ============================================================================
#  void trmm(long m, long n, double alpha, const double *A, double *B)
#
#  Computes   B := alpha * A^T * B      (in place)
#
#  A : m x m unit lower triangular, row-major.  Only the strictly lower part
#      A(k,i) with k > i is ever read (diagonal assumed 1, rest ignored).
#  B : m x n row-major, overwritten with the result.
#
#  Method (safe for in-place update because rows are consumed in increasing
#  order of index):
#    1) Scale every element of B by alpha:  B' = alpha*B
#       (then A^T * B' == alpha * A^T * B, the wanted result)
#    2) for i = 0 .. m-1:
#           row_i := row_i + sum_{k=i+1}^{m-1} A(k,i) * row_k
#       When row i is updated, rows k > i still hold their original
#       (scaled) values, exactly what the formula needs.
#
#  System V AMD64 ABI:   rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
#  Instruction set: AVX (256-bit VEX, no AVX-512, no FMA).
# ============================================================================

        .text
        .p2align 5
        .globl  trmm
        .type   trmm, @function
trmm:
        push    %r15
        push    %r14
        push    %r13
        push    %r12
        push    %rbx
        push    %rbp

        mov     %rdi, %rbp              # rbp = m
        mov     %rsi, %rbx              # rbx = n
        mov     %rdx, %r12              # r12 = A
        mov     %rcx, %r13              # r13 = B
        vbroadcastsd %xmm0, %ymm0       # ymm0 = {alpha x4}

# --------------------------------------------------------------------------
# Phase 1: multiply every element of B by alpha (m*n contiguous doubles).
# --------------------------------------------------------------------------
        mov     %rbp, %rax
        imul    %rbx, %rax              # rax = m*n
        mov     %r13, %rcx              # rcx -> B
        mov     %rax, %r8
        shr     $3, %r8                 # number of 8-double chunks
        je      .Ls_tail
        .p2align 4
.Ls_8:
        vmulpd  (%rcx), %ymm0, %ymm2
        vmulpd  32(%rcx), %ymm0, %ymm3
        vmovupd %ymm2, (%rcx)
        vmovupd %ymm3, 32(%rcx)
        add     $64, %rcx
        dec     %r8
        jne     .Ls_8
.Ls_tail:
        mov     %rax, %r8
        and     $7, %r8                 # leftover elements (0..7)
        je      .Ls_end
        test    $4, %r8
        je      .Ls_2
        vmulpd  (%rcx), %ymm0, %ymm2
        vmovupd %ymm2, (%rcx)
        add     $32, %rcx
.Ls_2:
        test    $2, %r8
        je      .Ls_1
        vmulpd  (%rcx), %xmm0, %xmm2
        vmovupd %xmm2, (%rcx)
        add     $16, %rcx
.Ls_1:
        test    $1, %r8
        je      .Ls_end
        vmulsd  (%rcx), %xmm0, %xmm2
        vmovsd  %xmm2, (%rcx)
.Ls_end:

# --------------------------------------------------------------------------
# Phase 2:
#   for i = 0 .. m-1:
#     for k = i+1 .. m-1:
#        row_i += A(k,i) * row_k
# --------------------------------------------------------------------------
        xor     %r14d, %r14d            # i = 0
.Li_loop:
        cmp     %rbp, %r14
        jge     .Ldone

        mov     %r14, %rax
        imul    %rbx, %rax              # i*n
        lea     (%r13,%rax,8), %r10     # r10 = &B[i][0]      (row i)

        lea     1(%r14), %r15           # k = i+1
        mov     %r15, %rax
        imul    %rbp, %rax              # (i+1)*m
        add     %r14, %rax              # (i+1)*m + i
        lea     (%r12,%rax,8), %r11     # r11 = &A(i+1, i)

        mov     %r15, %rax
        imul    %rbx, %rax              # (i+1)*n
        lea     (%r13,%rax,8), %rdx     # rdx = &B[i+1][0]

.Lk_loop:
        cmp     %rbp, %r15
        jge     .Lk_done                # k == m -> row i complete

        vbroadcastsd (%r11), %ymm1       # ymm1 = A(k,i)
        mov     %r10, %rcx              # rcx -> row i
        mov     %rdx, %r9               # r9  -> row k
        mov     %rbx, %r8
        shr     $3, %r8
        je      .La_tail
        .p2align 4
.La_8:
        vmulpd  (%r9), %ymm1, %ymm4     # s * rowK[j..j+3]
        vmulpd  32(%r9), %ymm1, %ymm5
        vaddpd  (%rcx), %ymm4, %ymm2    # rowI[j..j+3] + s*rowK
        vaddpd  32(%rcx), %ymm5, %ymm3
        vmovupd %ymm2, (%rcx)
        vmovupd %ymm3, 32(%rcx)
        add     $64, %rcx
        add     $64, %r9
        dec     %r8
        jne     .La_8
.La_tail:
        mov     %rbx, %r8
        and     $7, %r8                 # leftover elements (0..7)
        je      .La_end
        test    $4, %r8
        je      .La_2
        vmulpd  (%r9), %ymm1, %ymm4
        vaddpd  (%rcx), %ymm4, %ymm2
        vmovupd %ymm2, (%rcx)
        add     $32, %rcx
        add     $32, %r9
.La_2:
        test    $2, %r8
        je      .La_1
        vmulpd  (%r9), %xmm1, %xmm4
        vaddpd  (%rcx), %xmm4, %xmm2
        vmovupd %xmm2, (%rcx)
        add     $16, %rcx
        add     $16, %r9
.La_1:
        test    $1, %r8
        je      .La_end
        vmulsd  (%r9), %xmm1, %xmm4
        vaddsd  (%rcx), %xmm4, %xmm2
        vmovsd  %xmm2, (%rcx)
.La_end:
        add     $1, %r15                        # k++
        lea     (%r11,%rbp,8), %r11             # &A(k+1, i)   (+m doubles)
        lea     (%rdx,%rbx,8), %rdx             # &B[k+1][0]   (+n doubles)
        jmp     .Lk_loop
.Lk_done:
        add     $1, %r14                        # i++
        jmp     .Li_loop

.Ldone:
        vzeroupper
        pop     %rbp
        pop     %rbx
        pop     %r12
        pop     %r13
        pop     %r14
        pop     %r15
        ret
.size   trmm, .-trmm
