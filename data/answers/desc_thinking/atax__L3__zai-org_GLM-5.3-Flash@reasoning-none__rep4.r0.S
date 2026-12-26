# ---------------------------------------------------------------------------
# atax.S -- y = A^T * (A * x) for a row-major m x n matrix A.
#
#   void atax(long m, long n, const double *A, const double *x,
#             double *y, double *tmp);
#
#   Step 1:  tmp[i] = sum_j A[i*n+j] * x[j]     (tmp = A * x)
#   Step 2:  y[j]   = sum_i A[i*n+j] * tmp[i]   (y = A^T * tmp)
#            (computed row-wise: y is zeroed, then for each row i we do
#             the scaled row addition y[j] += A[i*n+j] * tmp[i])
#
# GNU assembler, AT&T syntax, x86-64 System V ABI (SysV argument registers).
# Uses 256-bit AVX plus the AVX2 vbroadcastsd; no AVX-512, no FMA.
# No function calls.  Works for any runtime m, n >= 1.
#
# Register map:
#   %rbp = m   %r12 = n   %r13 = A   %r14 = x   %r15 = y   %rbx = tmp
#   %r10 = n/4 (full 4-double blocks)    %r11 = n mod 4 (scalar tail count)
# ---------------------------------------------------------------------------

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp          # %rbp = m
        movq    %rsi, %r12          # %r12 = n
        movq    %rdx, %r13          # %r13 = A
        movq    %rcx, %r14          # %r14 = x
        movq    %r8,  %r15          # %r15 = y
        movq    %r9,  %rbx          # %rbx = tmp

        movq    %r12, %r10
        shrq    $2, %r10            # %r10 = number of full 4-double blocks
        movq    %r12, %r11
        andq    $3, %r11            # %r11 = trailing elements of n

        # ------------------------------------------------------------------
        # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
        # ------------------------------------------------------------------
        movq    %rbp, %rdx          # rows left
        movq    %r13, %rcx          # current row pointer
        movq    %rbx, %rdi          # tmp write pointer
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1 = 0
        movq    %r10, %rsi
        shrq    $1, %rsi            # pairs of 4-double blocks
        jz      .Lp1_single
        movq    %r14, %r8           # x pointer
        movq    %rcx, %r9           # row pointer
.Lp1_pair:
        vmovupd 0(%r8),  %ymm2      # x[j..j+3]
        vmovupd 0(%r9),  %ymm3      # A[i][j..j+3]
        vmulpd  %ymm3,  %ymm2, %ymm2
        vaddpd  %ymm2,  %ymm0, %ymm0
        vmovupd 32(%r8), %ymm2
        vmovupd 32(%r9), %ymm3
        vmulpd  %ymm3,  %ymm2, %ymm2
        vaddpd  %ymm2,  %ymm1, %ymm1
        addq    $64, %r8
        addq    $64, %r9
        decq    %rsi
        jnz     .Lp1_pair
.Lp1_single:
        testq   $1, %r10            # one leftover 4-double block?
        jz      .Lp1_hsum
        movq    %r10, %rax
        shlq    $5, %rax
        subq    $32, %rax
        vmovupd (%r14,%rax), %ymm2
        vmovupd (%rcx,%rax), %ymm3
        vmulpd  %ymm3,  %ymm2, %ymm2
        vaddpd  %ymm2,  %ymm0, %ymm0
.Lp1_hsum:                          # reduce acc0+acc1 to a scalar
        vaddpd        %ymm1, %ymm0, %ymm0
        vextractf128  $1, %ymm0, %xmm1
        vaddpd        %xmm1, %xmm0, %xmm0
        vunpckhpd     %xmm0, %xmm0, %xmm1
        vaddsd        %xmm1, %xmm0, %xmm0
        testq   %r11, %r11          # scalar tail (n % 4 elements)
        jz      .Lp1_store
        movq    %r10, %rax
        shlq    $5, %rax
        leaq    (%r14,%rax), %r8    # x + 4*(n/4) elements
        leaq    (%rcx,%rax), %r9    # row + 4*(n/4) elements
        movq    %r11, %rsi
.Lp1_tloop:
        vmovsd  (%r9), %xmm2        # A[i*n+j]
        vmulsd  (%r8), %xmm2, %xmm2 # * x[j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r8
        addq    $8, %r9
        decq    %rsi
        jnz     .Lp1_tloop
.Lp1_store:
        vmovsd  %xmm0, (%rdi)       # tmp[i] = dot product
        addq    $8, %rdi
        leaq    (%rcx,%r12,8), %rcx # advance row pointer by n doubles
        decq    %rdx
        jnz     .Lp1_row

        # ------------------------------------------------------------------
        # Phase 2: y = 0, then for each i: y[j] += A[i*n+j] * tmp[i]
        # ------------------------------------------------------------------

        # zero the n elements of y
        vxorps  %ymm0, %ymm0, %ymm0     # zero pattern
        movq    %r15, %rcx
        movq    %r10, %rdx
        testq   %rdx, %rdx
        jz      .Lz_tail
.Lz_loop:
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lz_loop
.Lz_tail:
        testq   %r11, %r11
        jz      .Lz_done
        movq    %r11, %rsi
.Lz_sloop:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rsi
        jnz     .Lz_sloop
.Lz_done:

        # row-wise scaled accumulation: y += tmp[i] * (row i of A)
        movq    %rbp, %rdx          # rows left
        movq    %r13, %rcx          # current row pointer
        movq    %rbx, %r8           # tmp read pointer
.Lp2_row:
        vbroadcastsd (%r8), %ymm2    # t = tmp[i] in all four lanes (AVX2)
        vmovsd  (%r8), %xmm3         # scalar copy of t for the tail
        movq    %r15, %rdi
        movq    %r10, %rsi
        testq   %rsi, %rsi
        jz      .Lp2_tail
        movq    %rcx, %r9
.Lp2_vloop:
        vmovupd (%rdi), %ymm0        # y[j..j+3]
        vmovupd (%r9),  %ymm1        # A[i][j..j+3]
        vmulpd  %ymm2,  %ymm1, %ymm1 # * tmp[i]
        vaddpd  %ymm1,  %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %r9
        addq    $32, %rdi
        decq    %rsi
        jnz     .Lp2_vloop
.Lp2_tail:
        testq   %r11, %r11
        jz      .Lp2_next
        movq    %r10, %rax
        shlq    $5, %rax
        leaq    (%rcx,%rax), %r9    # row + 4*(n/4) elements
        movq    %r11, %rsi
.Lp2_tloop:
        vmovsd  (%rdi), %xmm0        # y[j]
        vmulsd  (%r9),  %xmm3, %xmm1 # A[i][j] * tmp[i]
        vaddsd  %xmm1,  %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %r9
        decq    %rsi
        jnz     .Lp2_tloop
.Lp2_next:
        leaq    (%rcx,%r12,8), %rcx # next row of A
        addq    $8, %r8             # next tmp element
        decq    %rdx
        jnz     .Lp2_row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
