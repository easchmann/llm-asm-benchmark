#
# void atax(long m, long n, const double *A,
#           const double *x, double *y, double *tmp)
#
# y = A^T * (A * x)
#
# System V x86-64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
#
    .text
    .globl  atax
    .type   atax, @function

atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rsi, %rbp
    andq    $-16, %rbp              # n16 = n rounded down to a multiple of 16

#---------------------------------------------------------------
# Phase 1: tmp[i] = dot(A[i,0:n], x[0:n])  for each row i
#---------------------------------------------------------------
    xorq    %r12, %r12              # i = 0
.Lp1_row:
    cmpq    %rdi, %r12
    jge     .Lp1_done

    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%rdx,%rax,8), %r13     # r13 = &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0     # four vector accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rbx, %rbx              # j = 0
.Lp1_v16:                           # 16 doubles per iteration
    cmpq    %rbp, %rbx
    jge     .Lp1_v16_done
    vmovupd (%r13,%rbx,8), %ymm4
    vmovupd 32(%r13,%rbx,8), %ymm5
    vmovupd 64(%r13,%rbx,8), %ymm6
    vmovupd 96(%r13,%rbx,8), %ymm7
    vmulpd  (%rcx,%rbx,8), %ymm4, %ymm4
    vmulpd  32(%rcx,%rbx,8), %ymm5, %ymm5
    vmulpd  64(%rcx,%rbx,8), %ymm6, %ymm6
    vmulpd  96(%rcx,%rbx,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rbx
    jmp     .Lp1_v16
.Lp1_v16_done:

    vaddpd  %ymm1, %ymm0, %ymm0     # fold accumulators together
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lp1_v4:                            # vector tail: 4 doubles at a time
    leaq    4(%rbx), %rax
    cmpq    %rsi, %rax
    jg      .Lp1_v4_done
    vmovupd (%r13,%rbx,8), %ymm4
    vmulpd  (%rcx,%rbx,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    movq    %rax, %rbx
    jmp     .Lp1_v4
.Lp1_v4_done:

    vextractf128 $1, %ymm0, %xmm1   # horizontal sum of ymm0 -> xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lp1_s:                             # scalar tail
    cmpq    %rsi, %rbx
    jge     .Lp1_s_done
    vmovsd  (%r13,%rbx,8), %xmm1
    vmulsd  (%rcx,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx
    jmp     .Lp1_s
.Lp1_s_done:

    vmovsd  %xmm0, (%r9,%r12,8)     # tmp[i] = dot product
    incq    %r12
    jmp     .Lp1_row
.Lp1_done:

#---------------------------------------------------------------
# Phase 2: y[j] = 0  for j in 0..n-1
#---------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbx, %rbx
.Lzero4:
    leaq    4(%rbx), %rax
    cmpq    %rsi, %rax
    jg      .Lzero4_done
    vmovupd %ymm0, (%r8,%rbx,8)
    movq    %rax, %rbx
    jmp     .Lzero4
.Lzero4_done:
.Lzero1:
    cmpq    %rsi, %rbx
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lzero1
.Lzero_done:

#---------------------------------------------------------------
# Phase 3: for each row i:  y[0:n] += A[i,0:n] * tmp[i]
#---------------------------------------------------------------
    xorq    %r12, %r12              # i = 0
.Lp3_row:
    cmpq    %rdi, %r12
    jge     .Lp3_done

    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%rdx,%rax,8), %r13     # r13 = &A[i*n]

    vbroadcastsd (%r9,%r12,8), %ymm1    # ymm1 = tmp[i] in all lanes

    xorq    %rbx, %rbx              # j = 0
.Lp3_v16:                           # 16 doubles per iteration
    cmpq    %rbp, %rbx
    jge     .Lp3_v16_done
    vmovupd (%r13,%rbx,8), %ymm2
    vmovupd 32(%r13,%rbx,8), %ymm3
    vmovupd 64(%r13,%rbx,8), %ymm4
    vmovupd 96(%r13,%rbx,8), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  (%r8,%rbx,8), %ymm2, %ymm2
    vaddpd  32(%r8,%rbx,8), %ymm3, %ymm3
    vaddpd  64(%r8,%rbx,8), %ymm4, %ymm4
    vaddpd  96(%r8,%rbx,8), %ymm5, %ymm5
    vmovupd %ymm2, (%r8,%rbx,8)
    vmovupd %ymm3, 32(%r8,%rbx,8)
    vmovupd %ymm4, 64(%r8,%rbx,8)
    vmovupd %ymm5, 96(%r8,%rbx,8)
    addq    $16, %rbx
    jmp     .Lp3_v16
.Lp3_v16_done:

.Lp3_v4:                            # vector tail: 4 doubles at a time
    leaq    4(%rbx), %rax
    cmpq    %rsi, %rax
    jg      .Lp3_v4_done
    vmovupd (%r13,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rbx,8)
    movq    %rax, %rbx
    jmp     .Lp3_v4
.Lp3_v4_done:

.Lp3_s:                             # scalar tail
    cmpq    %rsi, %rbx
    jge     .Lp3_s_done
    vmovsd  (%r13,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lp3_s
.Lp3_s_done:

    incq    %r12
    jmp     .Lp3_row
.Lp3_done:

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
