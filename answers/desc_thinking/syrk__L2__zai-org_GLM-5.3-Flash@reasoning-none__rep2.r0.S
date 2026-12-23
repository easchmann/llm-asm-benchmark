# -----------------------------------------------------------------------------
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   C = alpha * A * A^T + beta * C    restricted to the lower triangle of C
#                                     (including the diagonal, j <= i).
#
# C is n x n, A is n x m, both stored row-major.  Entries of C above the
# diagonal are never read or written, so they remain unchanged.
#
# For every 0 <= j <= i < n:
#     C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k] + beta * C[i][j]
#
# System V AMD64 arguments:
#   n     -> rdi        m     -> rsi
#   alpha -> xmm0       beta  -> xmm1
#   C     -> rdx        A     -> rcx
#
# Uses only SSE2/AVX (256-bit) instructions, no AVX-512, no calls.
# -----------------------------------------------------------------------------
        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r13              # r13 = n
        mov     %rsi, %r14              # r14 = m
        mov     %rdx, %rbx              # rbx = C (base pointer)
        mov     %rcx, %r12              # r12 = A (base pointer)
        vmovapd %xmm0, %xmm2            # xmm2 = alpha
        vmovapd %xmm1, %xmm3            # xmm3 = beta

        # --- byte strides ---------------------------------------------------
        mov     %r14, %rbp
        shl     $3, %rbp                # rbp = 8*m : byte stride of A rows
        mov     %r13, %r15
        shl     $3, %r15                # r15 = 8*n : byte stride of C rows

        mov     %r13, %r8               # r8 = n (row counter, counts down)

        # r10 = &A[(n-1)][0]
        mov     %r13, %rax
        sub     $1, %rax
        imul    %rbp, %rax
        add     %r12, %rax
        mov     %rax, %r10

        # r11 = &C[(n-1)][0]
        mov     %r13, %rax
        sub     $1, %rax
        imul    %r15, %rax
        add     %rbx, %rax
        mov     %rax, %r11

        # Walk i from n-1 down to 0; for each i update C[i][0..i].
.Lrow_loop:
        sub     $1, %r8                 # i = r8
        lea     1(%r8), %rax            # rax = i+1 : number of columns to update
        mov     %r12, %r9               # r9 = &A[j][0], starting with j = 0
        mov     %r11, %rcx              # rcx = &C[i][0]

.Lcol_loop:
        # ---- dot = sum_k A[i][k] * A[j][k] --------------------------------
        vxorpd  %xmm4, %xmm4, %xmm4     # vector accumulator #1
        vxorpd  %xmm5, %xmm5, %xmm5     # vector accumulator #2
        vxorpd  %xmm6, %xmm6, %xmm6     # scalar accumulator (tail)

        mov     %r14, %rdx              # rdx = remaining element count = m
        mov     %r10, %rdi              # rdi = traversal pointer of row i
        mov     %r9,  %rsi              # rsi = traversal pointer of row j

        # ---- 8 doubles per iteration (2 x 256-bit chunks) -----------------
.Lvec8:
        cmp     $8, %rdx
        jb      .Lvec4
        vmovupd (%rdi), %ymm0           # chunk 1 of row i
        vmovupd (%rsi), %ymm1           # chunk 1 of row j
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd 32(%rdi), %ymm1         # chunk 2 of row i
        vmovupd 32(%rsi), %ymm0         # chunk 2 of row j
        vmulpd  %ymm0, %ymm1, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5
        lea     64(%rdi), %rdi
        lea     64(%rsi), %rsi
        sub     $8, %rdx
        cmp     $8, %rdx
        jae     .Lvec8

        # ---- 4 doubles per iteration --------------------------------------
.Lvec4:
        cmp     $4, %rdx
        jb      .Ltail0
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        lea     32(%rdi), %rdi
        lea     32(%rsi), %rsi
        sub     $4, %rdx
        jmp     .Lvec4

        # ---- 0..3 remaining doubles, scalar -------------------------------
.Ltail0:
        test    %rdx, %rdx
        je      .Lreduce
.Ltail:
        vmovsd  (%rdi), %xmm0
        vmulsd  (%rsi), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        lea     8(%rdi), %rdi
        lea     8(%rsi), %rsi
        sub     $1, %rdx
        jne     .Ltail

        # ---- horizontal reduction to a single double ----------------------
.Lreduce:
        vaddpd  %ymm5, %ymm4, %ymm4     # combine vector accumulators
        vextractf128 $1, %ymm4, %xmm0   # xmm0 = [v2, v3]
        vaddpd  %xmm4, %xmm0, %xmm0     # xmm0 = [v0+v2, v1+v3]
        vhaddpd %xmm0, %xmm0, %xmm0     # lane 0 = complete dot product
        vaddsd  %xmm0, %xmm6, %xmm6     # add scalar tail part

        # ---- C[i][j] = alpha*dot + beta*C[i][j] ---------------------------
        vmovapd %xmm6, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0     # alpha * dot
        vmovsd  (%rcx), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6     # beta * C[i][j]
        vaddsd  %xmm0, %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx)

        add     $8, %rcx                # next column of C row i
        add     %rbp, %r9               # next row of A
        sub     $1, %rax
        jne     .Lcol_loop

        sub     %rbp, %r10              # advance to row i-1 of A
        sub     %r15, %r11              # advance to row i-1 of C
        test    %r8, %r8
        jne     .Lrow_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
