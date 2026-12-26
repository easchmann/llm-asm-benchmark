# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j]   * y_1[j]
# x2[i] += sum_j A[j][i]   * y_2[j]
#
# System V AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12          # r12 = n
    movq    %r9,  %r13          # r13 = A
    movq    %rcx, %r14          # r14 = y_1
    movq    %r8,  %r15          # r15 = y_2
    movq    %rsi, %rbx          # rbx = x1
    movq    %rdx, %rbp          # rbp = x2

/* ================= Pass 1: x1[i] += dot(row i of A, y_1) ================= */

    xorl    %eax, %eax          # rax = i
.Lrow_outer:
    movq    %rax, %rsi
    imulq   %r12, %rsi          # rsi = i*n
    leaq    (%r13,%rsi,8), %r8  # r8  = &A[i][0]
    movq    %r14, %r10          # r10 = y_1 pointer
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0
    movq    %r12, %rcx
    andq    $-4, %rcx           # rcx = n & ~3 (vector element count)
    jz      .Lt1
.Lvec1:
    vmovupd (%r8), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %r10
    subq    $4, %rcx
    jnz     .Lvec1
.Lt1:
    # horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # scalar tail: remaining j = n & 3
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Ltail_done1
.Ltail1:
    vmovsd  (%r8), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %r10
    decq    %rcx
    jnz     .Ltail1
.Ltail_done1:
    vmovsd  (%rbx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lrow_outer

/* ============ Pass 2: x2[i] += dot(column i of A, y_2) ============
   Vectorize across the output index: process columns i..i+3 at
   once; the inner j loop walks down the rows (stride n doubles). */

    movq    %r12, %rdx
    shlq    $3, %rdx            # rdx = n*8 (row stride in bytes)
    xorl    %esi, %esi          # rsi = i (column group start)
.Lcolgrp_outer:
    leaq    4(%rsi), %rcx
    cmpq    %r12, %rcx
    ja      .Lcol_rest          # need i+4 <= n
    leaq    (%r13,%rsi,8), %r10 # r10 = &A[0][i]
    movq    %r15, %r11          # r11 = y_2 pointer
    vmovupd (%rbp,%rsi,8), %ymm0    # accumulator = initial x2[i..i+3]
    movq    %r12, %rcx          # j = n, runs to 0
.Lcol_inner:
    vbroadcastsd (%r11), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %rdx, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lcol_inner
    vmovupd %ymm0, (%rbp,%rsi,8)
    addq    $4, %rsi
    jmp     .Lcolgrp_outer

.Lcol_rest:
    # remainder columns i = (n & ~3) .. n-1, one at a time
    movq    %r12, %rsi
    andq    $-4, %rsi
.Lcolr_loop:
    cmpq    %r12, %rsi
    jae     .Ldone
    leaq    (%r13,%rsi,8), %r10 # r10 = &A[0][i]
    movq    %r15, %r11
    vxorpd  %xmm0, %xmm0, %xmm0 # scalar accumulator = 0
    movq    %r12, %rcx
.Lcolr_inner:
    vmovsd  (%r11), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %rdx, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lcolr_inner
    vmovsd  (%rbp,%rsi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rsi,8)
    incq    %rsi
    jmp     .Lcolr_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mvt, .-mvt
