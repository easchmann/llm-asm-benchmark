# ---------------------------------------------------------------------------
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B);
#
#   C := alpha * A * B + beta * C
#
# Row-major storage:
#   A is ni x nk, B is nk x nj, C is ni x nj
#   element (i,j) of a matrix with c columns lives at index i*c + j
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Algorithm: for each row i of A/C and each 4 (or 8) wide block of columns,
# the dot products  s_j = sum_k A[i][k]*B[k][j]  are accumulated in vector
# registers in the natural k order (k = 0 .. nk-1), and finally
#   C[i][j] = alpha * s_j + beta * C[i][j]   (exactly like the naive code,
#                                             just 4/8 columns at a time).
# A scalar loop handles the remaining < 4 columns of a row.
#
# All unaligned loads/stores are used (vmovupd); no assumptions about the
# sizes are made.  Only SSE2/AVX/AVX2 instructions are used.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        # --- callee-saved registers used below ---
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r14

        # --- move the long-lived arguments into registers ---
        movq    %rdi, %r10              # r10 = ni
        movq    %rsi, %r12              # r12 = nj
        movq    %rdx, %rbx              # rbx = nk
        movq    %r9,  %rbp              # rbp = B (base)
        movq    %rsi, %r14
        shlq    $3,   %r14              # r14 = 8*nj  (row stride)
        #                                                       r8 = A, rcx = C

        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha (all lanes)
        vbroadcastsd %xmm1, %ymm13      # ymm13 = beta  (all lanes)

        xorl    %r11d, %r11d            # i = 0

.Li_loop:
        cmpq    %r10, %r11
        jae     .Ldone

        xorl    %esi, %esi              # j = 0

        # ----------------------------------------------------------------
        # inner blocks of 8 columns (2 accumulator vectors)
        # ----------------------------------------------------------------
.Lj8:
        leaq    8(%rsi), %rdi           # rdi = j + 8
        cmpq    %r12, %rdi
        ja      .Lj4                    # not enough columns left

        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1 = 0
        leaq    (%rbp,%rsi,8), %rax     # pB   = &B[0][j]
        movq    %r8,  %rdx              # pA   = &A[i][0]
        xorl    %edi, %edi              # k = 0

.Lk8:
        vbroadcastsd (%rdx), %ymm2       # a = A[i][k]
        vmovupd (%rax), %ymm3            # B[k][j   .. j+3]
        vmovupd 32(%rax), %ymm4          # B[k][j+4 .. j+7]
        vmulpd  %ymm3, %ymm2, %ymm5
        vmulpd  %ymm4, %ymm2, %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $8, %rdx                # pA++
        addq    %r14, %rax              # next row of B
        incq    %rdi                    # k++
        cmpq    %rbx, %rdi
        jb      .Lk8

        leaq    (%rcx,%rsi,8), %rax     # pC = &C[i][j]
        vmovupd (%rax), %ymm3           # C[i][j .. j+3]
        vmovupd 32(%rax), %ymm4         # C[i][j+4 .. j+7]
        vmulpd  %ymm13, %ymm3, %ymm3    # beta * C
        vmulpd  %ymm13, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm0, %ymm0    # alpha * acc
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $8, %rsi                # j += 8
        jmp     .Lj8

        # ----------------------------------------------------------------
        # inner block of 4 columns (one accumulator vector)
        # ----------------------------------------------------------------
.Lj4:
        leaq    4(%rsi), %rdi           # rdi = j + 4
        cmpq    %r12, %rdi
        ja      .Ljtail                 # not enough columns left

        vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0
        leaq    (%rbp,%rsi,8), %rax     # pB = &B[0][j]
        movq    %r8,  %rdx              # pA = &A[i][0]
        xorl    %edi, %edi              # k = 0

.Lk4:
        vbroadcastsd (%rdx), %ymm2      # a = A[i][k]
        vmovupd (%rax), %ymm3           # B[k][j .. j+3]
        vmulpd  %ymm3, %ymm2, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rdx
        addq    %r14, %rax
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .Lk4

        leaq    (%rcx,%rsi,8), %rax     # pC = &C[i][j]
        vmovupd (%rax), %ymm3
        vmulpd  %ymm13, %ymm3, %ymm3    # beta * C
        vmulpd  %ymm15, %ymm0, %ymm0    # alpha * acc
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $4, %rsi                # j += 4
        jmp     .Lj4

        # ----------------------------------------------------------------
        # scalar tail (the last 0..3 columns of the row)
        # ----------------------------------------------------------------
.Ljtail:
        cmpq    %r12, %rsi
        jae     .Lnext_i

        vxorpd  %xmm0, %xmm0, %xmm0     # s = 0
        leaq    (%rbp,%rsi,8), %rax     # pB = &B[k?][j]
        movq    %r8,  %rdx              # pA = &A[i][0]
        xorl    %edi, %edi              # k = 0

.Lks:
        vmovsd  (%rdx), %xmm2           # a = A[i][k]
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %r14, %rax
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .Lks

        vmulsd  %xmm15, %xmm0, %xmm0             # alpha * s
        vmulsd  (%rcx,%rsi,8), %xmm13, %xmm2      # beta * C[i][j]
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rsi,8)
        incq    %rsi                            # j++
        jmp     .Ljtail

        # ----------------------------------------------------------------
        # next row i
        # ----------------------------------------------------------------
.Lnext_i:
        addq    %rbx, %r8               # pointer to next row of A (+ nk)
        addq    %r12, %rcx              # pointer to next row of C (+ nj)
        incq    %r11                    # i++
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
