    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   rdi = m
#   rsi = n
#   rdx = A   (row-major m x n)
#   rcx = x   (length n)
#   r8  = y   (length n, output)
#   r9  = tmp (length m, scratch)
#
# Computes: tmp = A x ; y = A^T tmp

atax:
    pushq   %rbx
    pushq   %rbp

    # r11 = n rounded down to a multiple of 4 (vector trip count)
    movq    %rsi, %r11
    andq    $-4, %r11

    # ---------------- Phase 1: tmp = A * x ----------------
    movq    %rdx, %rbx          # rbx = row pointer (marches by n)
    movq    %r9, %rbp           # rbp = tmp pointer (marches by 1)
    xorl    %r10d, %r10d        # i = 0
.Lp1_row:
    cmpq    %rdi, %r10
    jge     .Lp1_done

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator
    xorl    %eax, %eax          # j = 0

.Lp1_vec:                        # vectorized dot product, 4 doubles / iter
    cmpq    %r11, %rax
    jge     .Lp1_hsum
    vmovupd (%rbx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lp1_vec

.Lp1_hsum:                       # reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lp1_rem:                        # scalar tail (j from n_vec to n-1)
    cmpq    %rsi, %rax
    jge     .Lp1_store
    vmovsd  (%rbx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lp1_rem

.Lp1_store:
    vmovsd  %xmm0, (%rbp)       # tmp[i] = dot(row i, x)
    addq    $8, %rbp
    leaq    (%rbx,%rsi,8), %rbx # next row: rbx += n (elements)
    incq    %r10
    jmp     .Lp1_row
.Lp1_done:

    # ---------------- Phase 2: y = A^T * tmp ----------------
    # zero y (its initial contents are undefined)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax          # j = 0
.Lp2_zerovec:
    cmpq    %r11, %rax
    jge     .Lp2_zerorem
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_zerovec
.Lp2_zerorem:
    cmpq    %rsi, %rax
    jge     .Lp2_init
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lp2_zerorem

.Lp2_init:
    movq    %rdx, %rbx          # rbx = row pointer
    movq    %r9, %rbp           # rbp = tmp pointer
    xorl    %r10d, %r10d        # i = 0
.Lp2_row:
    cmpq    %rdi, %r10
    jge     .Ldone

    vbroadcastsd (%rbp), %ymm2  # ymm2 = tmp[i] in all lanes
    xorl    %eax, %eax          # j = 0

.Lp2_vec:                        # y[j..j+3] += A[i][j..j+3] * tmp[i]
    cmpq    %r11, %rax
    jge     .Lp2_rem
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%r8,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_vec

.Lp2_rem:                        # scalar tail
    cmpq    %rsi, %rax
    jge     .Lp2_next
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lp2_rem

.Lp2_next:
    addq    $8, %rbp
    leaq    (%rbx,%rsi,8), %rbx # next row
    incq    %r10
    jmp     .Lp2_row

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %rbx
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
