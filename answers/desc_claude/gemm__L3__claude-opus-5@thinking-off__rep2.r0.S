        .text
        .globl  gemm
        .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
# C = alpha*A*B + beta*C
#
# Strategy: for each row i of C, first scale that row by beta, then for
# each k accumulate (alpha*A[i][k]) * B[k][*] into it.  Both B[k][*] and
# C[i][*] are traversed with unit stride, so the inner loop is a plain
# AXPY that vectorizes 4 doubles per YMM register, unrolled by 4.
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

gemm:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi                      # ni <= 0 -> nothing to do
        jle     .Ldone
        test    %rsi, %rsi                      # nj <= 0 -> nothing to do
        jle     .Ldone

        vbroadcastsd    %xmm0, %ymm15           # ymm15 = alpha x4
        vbroadcastsd    %xmm1, %ymm14           # ymm14 = beta  x4

        mov     %rcx, %r10                      # r10 = &C[i][0]
        mov     %r8,  %r11                      # r11 = &A[i][0]

        mov     %rsi, %r12
        shl     $3, %r12                        # r12 = nj*8  (row stride of B and C)

        mov     %rsi, %rcx
        and     $-16, %rcx                      # rcx = nj & ~15  (main-loop bound)
        mov     %rsi, %rbx
        and     $-4, %rbx                       # rbx = nj & ~3   (4-wide bound)

        xor     %r13, %r13                      # i = 0

# =======================  loop over rows of C  =======================
.Lrow_loop:

# ---------------- step 1: C[i][0..nj-1] *= beta ----------------
        xor     %rax, %rax                      # j = 0
        test    %rcx, %rcx
        je      .Lscale_4

        .p2align 4
.Lscale_16:
        vmulpd    0(%r10,%rax,8), %ymm14, %ymm0
        vmulpd   32(%r10,%rax,8), %ymm14, %ymm1
        vmulpd   64(%r10,%rax,8), %ymm14, %ymm2
        vmulpd   96(%r10,%rax,8), %ymm14, %ymm3
        vmovupd %ymm0,   0(%r10,%rax,8)
        vmovupd %ymm1,  32(%r10,%rax,8)
        vmovupd %ymm2,  64(%r10,%rax,8)
        vmovupd %ymm3,  96(%r10,%rax,8)
        add     $16, %rax
        cmp     %rcx, %rax
        jb      .Lscale_16

.Lscale_4:
        cmp     %rbx, %rax
        jae     .Lscale_1
        .p2align 4
.Lscale_4loop:
        vmulpd  0(%r10,%rax,8), %ymm14, %ymm0
        vmovupd %ymm0, 0(%r10,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Lscale_4loop

.Lscale_1:
        cmp     %rsi, %rax
        jae     .Lscale_done
.Lscale_1loop:
        vmulsd  0(%r10,%rax,8), %xmm14, %xmm0
        vmovsd  %xmm0, 0(%r10,%rax,8)
        inc     %rax
        cmp     %rsi, %rax
        jb      .Lscale_1loop
.Lscale_done:

# ---- step 2: C[i][*] += (alpha*A[i][k]) * B[k][*]  for all k ----
        test    %rdx, %rdx
        jle     .Lnext_row

        mov     %r9,  %r14                      # r14 = &B[k][0], k = 0
        xor     %r15, %r15                      # k = 0

        .p2align 4
.Lk_loop:
        vbroadcastsd    (%r11,%r15,8), %ymm13   # A[i][k] x4
        vmulpd  %ymm15, %ymm13, %ymm13          # a = alpha * A[i][k]

        xor     %rax, %rax                      # j = 0
        test    %rcx, %rcx
        je      .Laxpy_4

        .p2align 4
.Laxpy_16:
        vmulpd    0(%r14,%rax,8), %ymm13, %ymm4
        vmulpd   32(%r14,%rax,8), %ymm13, %ymm5
        vmulpd   64(%r14,%rax,8), %ymm13, %ymm6
        vmulpd   96(%r14,%rax,8), %ymm13, %ymm7
        vaddpd    0(%r10,%rax,8), %ymm4, %ymm0
        vaddpd   32(%r10,%rax,8), %ymm5, %ymm1
        vaddpd   64(%r10,%rax,8), %ymm6, %ymm2
        vaddpd   96(%r10,%rax,8), %ymm7, %ymm3
        vmovupd %ymm0,   0(%r10,%rax,8)
        vmovupd %ymm1,  32(%r10,%rax,8)
        vmovupd %ymm2,  64(%r10,%rax,8)
        vmovupd %ymm3,  96(%r10,%rax,8)
        add     $16, %rax
        cmp     %rcx, %rax
        jb      .Laxpy_16

.Laxpy_4:
        cmp     %rbx, %rax
        jae     .Laxpy_1
        .p2align 4
.Laxpy_4loop:
        vmulpd  0(%r14,%rax,8), %ymm13, %ymm4
        vaddpd  0(%r10,%rax,8), %ymm4, %ymm0
        vmovupd %ymm0, 0(%r10,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Laxpy_4loop

.Laxpy_1:
        cmp     %rsi, %rax
        jae     .Lk_next
.Laxpy_1loop:
        vmulsd  0(%r14,%rax,8), %xmm13, %xmm4
        vaddsd  0(%r10,%rax,8), %xmm4, %xmm0
        vmovsd  %xmm0, 0(%r10,%rax,8)
        inc     %rax
        cmp     %rsi, %rax
        jb      .Laxpy_1loop

.Lk_next:
        add     %r12, %r14                      # B row pointer += nj
        inc     %r15
        cmp     %rdx, %r15
        jb      .Lk_loop

.Lnext_row:
        add     %r12, %r10                      # C row pointer += nj
        lea     (%r11,%rdx,8), %r11             # A row pointer += nk
        inc     %r13
        cmp     %rdi, %r13
        jb      .Lrow_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   gemm, .-gemm
        .section        .note.GNU-stack,"",@progbits
