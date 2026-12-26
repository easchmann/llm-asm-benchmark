#
# syrk.S
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = alpha * A * A^T + beta * C on the lower triangle of C
# (including the diagonal).  C is n x n, A is n x m, both row-major.
# Entries of C above the diagonal are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).  AVX (256-bit),
# no AVX-512, no function calls.
#
# Register allocation:
#   rbx = n                 rbp = 8*m  (byte row stride of A)
#   r12 = q : pointer to row j0 of A (current group start)
#   r13 = s : pointer to C[i][j] (store cursor within row i)
#   r14 = pointer to row i of C            r15 = pointer to row i of A
#   r10 = i (outer row counter, 0..n-1)
#   xmm0 = alpha   xmm1 = beta  (persistent, no calls are made)
# Stack slots: (%rsp) = m, 8(%rsp) = 8*n, 16(%rsp) = A base
#
# Loop structure: everything is vectorized over k (contraction dimension),
# so the vector bound depends only on m.  For each row i, the columns
# j = 0..i are processed in full groups of 4 (one shared load of A row i
# per k-step serves 4 dot products) followed by 0..3 single columns.

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    movq    %rsi, (%rsp)        # save m
    movq    %rdi, %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)       # save 8*n (byte row stride of C)
    movq    %rcx, 16(%rsp)      # save A base

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %rbp
    shlq    $3, %rbp            # rbp = 8*m (byte row stride of A)
    movq    %rdx, %r14          # r14 = C row i pointer (starts at row 0)
    movq    %rcx, %r15          # r15 = A row i pointer (starts at row 0)
    xorl    %r10d, %r10d        # i = 0

.Li_loop:
    movq    16(%rsp), %r12      # q = A base (j restarts at 0 every row)
    movq    %r14, %r13          # s = pointer to C[i][0]

    # ---------------- full groups of 4 columns ----------------
.Lgrp_loop:
    leaq    (%r12,%rbp,2), %rax
    addq    %rbp, %rax          # rax = q + 3*rbp  -> row j0+3
    cmpq    %r15, %rax
    ja      .Lsgl_check         # j0+3 > i  => no full group left

    # dot products for columns j0 .. j0+3, one shared load of A row i
    movq    %r15, %rax          # k-cursor into A row i
    movq    %r12, %rdi          # k-cursor into A row j0
    leaq    (%r12,%rbp), %r8    # A row j0+1
    leaq    (%r12,%rbp,2), %r9  # A row j0+2
    leaq    (%r9,%rbp), %rcx    # A row j0+3

    vxorpd  %ymm3, %ymm3, %ymm3     # acc j0
    vxorpd  %ymm4, %ymm4, %ymm4     # acc j0+1
    vxorpd  %ymm5, %ymm5, %ymm5     # acc j0+2
    vxorpd  %ymm6, %ymm6, %ymm6     # acc j0+3
    vxorpd  %xmm9, %xmm9, %xmm9     # scalar tail acc j0
    vxorpd  %xmm10, %xmm10, %xmm10  # scalar tail acc j0+1
    vxorpd  %xmm11, %xmm11, %xmm11  # scalar tail acc j0+2
    vxorpd  %xmm12, %xmm12, %xmm12  # scalar tail acc j0+3

    movq    (%rsp), %r11
    shrq    $2, %r11            # number of 4-wide k steps
    testq   %r11, %r11
    jz      .Lgkt
.Lgkv:
    vmovupd (%rax), %ymm2       # va = A[i][k..k+3]
    vmovupd (%rdi), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd (%r8), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%r9), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd (%rcx), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    addq    $32, %rax
    addq    $32, %rdi
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %rcx
    decq    %r11
    jnz     .Lgkv

.Lgkt:
    # scalar k tail (0..3 elements), shares the same k-cursors
    movq    (%rsp), %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lgupd
.Lgktl:
    vmovsd  (%rax), %xmm7       # a = A[i][k]
    vmovsd  (%rdi), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm9, %xmm9
    vmovsd  (%r8), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmovsd  (%r9), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm11, %xmm11
    vmovsd  (%rcx), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm12, %xmm12
    addq    $8, %rax
    addq    $8, %rdi
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lgktl

.Lgupd:
    # horizontal sum + fused alpha/beta update, one C entry per t
    # t = 0 (j0)
    vextractf128 $1, %ymm3, %xmm13
    vaddpd  %xmm3, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13      # lane0 = 4-lane sum
    vaddsd  %xmm9, %xmm13, %xmm13       # + scalar tail
    vmulsd  %xmm0, %xmm13, %xmm13       # * alpha
    vmovsd  (%r13), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14       # * beta
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r13)
    addq    $8, %r13
    # t = 1 (j0+1)
    vextractf128 $1, %ymm4, %xmm13
    vaddpd  %xmm4, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13
    vaddsd  %xmm10, %xmm13, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  (%r13), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r13)
    addq    $8, %r13
    # t = 2 (j0+2)
    vextractf128 $1, %ymm5, %xmm13
    vaddpd  %xmm5, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13
    vaddsd  %xmm11, %xmm13, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  (%r13), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r13)
    addq    $8, %r13
    # t = 3 (j0+3)
    vextractf128 $1, %ymm6, %xmm13
    vaddpd  %xmm6, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13
    vaddsd  %xmm12, %xmm13, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  (%r13), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r13)
    addq    $8, %r13

    leaq    (%r12,%rbp,4), %r12 # advance to next group (4 rows down)
    jmp     .Lgrp_loop

    # ---------------- trailing 0..3 single columns ----------------
.Lsgl_check:
    cmpq    %r15, %r12          # row j <= row i ?
    ja      .Li_next
.Lsgl_body:
    # dot product for column j (q = r12), including the diagonal j = i
    movq    %r15, %rax
    movq    %r12, %rdi
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm9, %xmm9, %xmm9

    movq    (%rsp), %r11
    shrq    $2, %r11
    testq   %r11, %r11
    jz      .Lskt
.Lskv:
    vmovupd (%rax), %ymm2       # va = A[i][k..k+3]
    vmovupd (%rdi), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $32, %rax
    addq    $32, %rdi
    decq    %r11
    jnz     .Lskv

.Lskt:
    movq    (%rsp), %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lskupd
.Lsktl:
    vmovsd  (%rax), %xmm7
    vmovsd  (%rdi), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm9, %xmm9
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rdx
    jnz     .Lsktl

.Lskupd:
    vextractf128 $1, %ymm3, %xmm13
    vaddpd  %xmm3, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13
    vaddsd  %xmm9, %xmm13, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  (%r13), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmovsd  %xmm14, (%r13)
    addq    $8, %r13
    addq    %rbp, %r12          # next column j
    jmp     .Lsgl_check

.Li_next:
    addq    8(%rsp), %r14       # C row i pointer += 8*n
    addq    %rbp, %r15          # A row i pointer += 8*m
    incq    %r10
    cmpq    %rbx, %r10
    jb      .Li_loop

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk
