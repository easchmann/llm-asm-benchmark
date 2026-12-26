# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   for 0 <= i < n, 0 <= j <= i:
#       C[i*n + j] = alpha * sum_k A[i*m+k]*A[j*m+k] + beta * C[i*n + j]
#
# C is n x n, A is n x m, both row-major. Entries of C above the diagonal
# are left untouched. C and A do not overlap. n, m >= 1.
#
# GNU as, AT&T syntax, System V AMD64:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register map:
#   rbx = n                rdi = 8*n  (C row stride, bytes)
#   r12 = m                r8  = 8*m  (A row stride, bytes)
#   r9  = i, r13 = j (counts down)
#   r14 = &A[i][0], r15 = &C[i][0], r10 = &A[j][0], r11 = &C[i][j]
#   kernel scratch: rax, rcx, rdx, rsi ; accumulators ymm3, ymm6, xmm7
#   alpha and beta live in xmm0 / xmm1 throughout.

        .text
        .p2align 4
        .globl syrk
        .type  syrk, @function
syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        movq    %rdi, %rbx              # rbx = n
        movq    %rsi, %r12              # r12 = m
        movq    %rdx, %r15              # r15 = &C[0][0]
        movq    %rcx, %r14              # r14 = &A[0][0]
        shlq    $3, %rsi
        movq    %rsi, %r8               # r8 = 8*m bytes (A row stride)
        shlq    $3, %rdi                # rdi = 8*n bytes (C row stride)
        xorl    %r9d, %r9d              # i = 0

.Louter:
        cmpq    %rbx, %r9               # i < n ?
        jge     .Ldone

        movq    %r9,  %r13              # j starts at i, counts down to 0
        movq    %r14, %r10              # &A[j][0] starts at row i
        leaq    (%r15,%r9,8), %r11      # &C[i][i]

.Ljloop:
        # ---- dot = sum_k A[i][k] * A[j][k] ----------------------------
        leaq    (%r14,%r12,8), %rdx     # rdx = one-past end of A row i
        movq    %r12, %rsi
        shrq    $2, %rsi                # rsi = number of 4-wide blocks
        movq    %r14, %rax              # rax = &A[i][k]
        movq    %r10, %rcx              # rcx = &A[j][k]
        vpxor   %xmm3, %xmm3, %xmm3     # vector accumulator 0 = 0
        vpxor   %xmm6, %xmm6, %xmm6     # vector accumulator 1 = 0
        vpxor   %xmm7, %xmm7, %xmm7     # scalar tail accumulator = 0

.Lkvec:
        testq   %rsi, %rsi
        jz      .Lktail                 # no blocks left -> scalar remainder
        cmpq    $2, %rsi
        jb      .Lkone                  # single full block left
        # two full blocks (8 doubles), two independent accumulator chains
        vmovupd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd 32(%rax), %ymm2
        vmulpd  32(%rcx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        addq    $64, %rax
        addq    $64, %rcx
        subq    $2, %rsi
        jmp     .Lkvec
.Lkone:
        # one full block (4 doubles)
        vmovupd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $32, %rax
        addq    $32, %rcx

.Lktail:
        # scalar remainder: up to 3 doubles, no out-of-bounds access
        cmpq    %rdx, %rax
        jae     .Lkhoriz
        vmovsd  (%rax), %xmm4
        vmulsd  (%rcx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        addq    $8, %rax
        addq    $8, %rcx
        jmp     .Lktail

.Lkhoriz:
        vextractf128 $1, %ymm3, %xmm4
        vaddpd   %xmm3, %xmm4, %xmm4
        vhaddpd  %xmm4, %xmm4, %xmm4    # lane0 = sum of ymm3 lanes
        vextractf128 $1, %ymm6, %xmm5
        vaddpd   %xmm6, %xmm5, %xmm5
        vhaddpd  %xmm5, %xmm5, %xmm5
        vaddsd   %xmm5, %xmm4, %xmm4
        vaddsd   %xmm7, %xmm4, %xmm4    # xmm4 = full dot product

        # ---- C[i][j] = alpha*dot + beta*C[i][j] -----------------------
        vmulsd   %xmm0, %xmm4, %xmm4
        vmovsd   (%r11), %xmm2
        vmulsd   %xmm1, %xmm2, %xmm2
        vaddsd   %xmm2, %xmm4, %xmm4
        vmovsd   %xmm4, (%r11)

        subq    %r8, %r10               # A row j-1
        subq    $8, %r11                # &C[i][j-1]
        subq    $1, %r13
        jns     .Ljloop

        addq    %r8, %r14               # next A row
        addq    %rdi, %r15              # next C row
        addq    $1, %r9
        jmp     .Louter

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
