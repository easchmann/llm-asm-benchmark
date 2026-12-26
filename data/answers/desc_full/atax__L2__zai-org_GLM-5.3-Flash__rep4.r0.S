# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes y = A^T (A x):
#   phase 1: tmp[i] = sum_j A[i*n + j] * x[j]         (i = 0..m-1)
#   phase 2: y[j]   = sum_i A[i*n + j] * tmp[i]       (j = 0..n-1), y zeroed first
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses SSE2 for the row dot products and AVX/AVX2 (no AVX-512) for the
# transposed accumulation pass.
        .text
        .globl atax
atax:
        push %rbx
        push %r12
        push %r13
        push %r14

        # Callee-saved copies of the "base" arguments / counters.
        mov %rdi, %r12          # r12 = m
        mov %rdx, %r13          # r13 = A base pointer
        mov %r8,  %rbx          # rbx = y base pointer
        mov %r9,  %r14          # r14 = tmp base pointer

# ------------------------------------------------------------------
# Phase 1: tmp[i] = dot( A row i, x ),  i = 0 .. m-1
#   rdx : base of current A row (advanced by n doubles each row)
#   rcx : x base (unchanged; inner loop uses copies r10/r11)
#   r9  : running tmp write pointer
#   rdi : remaining row count
# ------------------------------------------------------------------
        mov %r12, %rdi          # rows remaining = m
.Lrow:
        mov %rsi, %rax          # j = n
        xorpd %xmm0, %xmm0      # acc0 = 0
        xorpd %xmm2, %xmm2      # acc1 = 0 (second accumulator for ILP)
        mov %rdx, %r10          # r10 = running pointer into A row
        mov %rcx, %r11          # r11 = running pointer into x
.Ldot2:                         # process pairs of doubles
        cmp $2, %rax
        jb .Ldot1
        movsd (%r10), %xmm1
        mulsd (%r11), %xmm1
        movsd 8(%r10), %xmm3
        mulsd 8(%r11), %xmm3
        addsd %xmm1, %xmm0
        addsd %xmm3, %xmm2
        add $16, %r10
        add $16, %r11
        sub $2, %rax
        jmp .Ldot2
.Ldot1:                         # one leftover element (rax is 0 or 1 here)
        test %rax, %rax
        jz .Ldotdone
        movsd (%r10), %xmm1
        mulsd (%r11), %xmm1
        addsd %xmm1, %xmm0
.Ldotdone:
        addsd %xmm2, %xmm0
        movsd %xmm0, (%r9)      # tmp[i] = result
        add $8, %r9
        lea (%rdx,%rsi,8), %rdx # advance to next A row
        dec %rdi
        jnz .Lrow

# ------------------------------------------------------------------
# Zero y[0..n-1] (y is output only, incoming contents undefined).
# ------------------------------------------------------------------
        mov %rsi, %rax
        mov %rbx, %r11
        xorpd %xmm0, %xmm0
.Lz2:
        cmp $2, %rax
        jb .Lz1
        movsd %xmm0, (%r11)
        movsd %xmm0, 8(%r11)
        add $16, %r11
        sub $2, %rax
        jmp .Lz2
.Lz1:
        test %rax, %rax
        jz .Lzdone
        movsd %xmm0, (%r11)
.Lzdone:

# ------------------------------------------------------------------
# Phase 2: for i = 0 .. m-1:  y[k] += tmp[i] * A[i*n + k],  k = 0..n-1
#   rdx : base of current A row (starts at A base, advances by n)
#   r9  : running pointer into tmp
#   rcx : remaining row count
#   ymm0: broadcast of tmp[i] for the whole inner loop
# ------------------------------------------------------------------
        mov %r13, %rdx          # A base
        mov %r14, %r9           # tmp running pointer
        mov %r12, %rcx          # i = m
.Li:
        movsd (%r9), %xmm4      # scalar tmp[i]
        vbroadcastsd %xmm4, %ymm0
        mov %rsi, %rax          # k = n
        mov %rdx, %r10          # running pointer into A row
        mov %rbx, %r11          # running pointer into y
.Lk4:                           # 4-way AVX blocks over k
        cmp $4, %rax
        jb .Lkrem
        vmovupd (%r10), %ymm1
        vmulpd %ymm0, %ymm1, %ymm1     # A[i][k..k+3] * tmp[i]
        vmovupd (%r11), %ymm2
        vaddpd %ymm1, %ymm2, %ymm2     # += y[k..k+3]
        vmovupd %ymm2, (%r11)
        add $32, %r10
        add $32, %r11
        sub $4, %rax
        jmp .Lk4
.Lkrem:                         # remainder: 0..3 doubles, scalar SSE2
        test $2, %rax
        jz .Lk1
        movsd (%r10), %xmm1
        mulsd %xmm4, %xmm1
        addsd (%r11), %xmm1
        movsd %xmm1, (%r11)
        movsd 8(%r10), %xmm1
        mulsd %xmm4, %xmm1
        addsd 8(%r11), %xmm1
        movsd %xmm1, 8(%r11)
        add $16, %r10
        add $16, %r11
.Lk1:
        test $1, %rax
        jz .Lkdone
        movsd (%r10), %xmm1
        mulsd %xmm4, %xmm1
        addsd (%r11), %xmm1
        movsd %xmm1, (%r11)
.Lkdone:
        add $8, %r9             # next tmp element
        lea (%rdx,%rsi,8), %rdx # next A row
        dec %rcx
        jnz .Li

        vzeroupper
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        ret
        .size atax, .-atax
