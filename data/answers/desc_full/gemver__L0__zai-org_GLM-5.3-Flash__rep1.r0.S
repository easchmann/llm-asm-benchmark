# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# GNU assembler (AT&T syntax), x86-64 System V.
# Uses AVX (SSE2 subset for a couple of scalar spills). No AVX-512, no calls.

        .text
        .globl  gemver
        .p2align 4
        .type   gemver, @function
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               # scratch: (%rsp)=alpha, 8(%rsp)=beta

        # SysV args: n=rdi alpha=xmm0 beta=xmm1 A=rsi u1=rdx v1=rcx u2=r8 v2=r9
        #            w=16(%rbp) x=24(%rbp) y=32(%rbp) z=40(%rbp)
        movq    %rdi, %r15              # r15 = n
        movq    %rsi, %r14              # r14 = A
        movsd   %xmm0, (%rsp)           # save alpha
        movsd   %xmm1, 8(%rsp)          # save beta

/* ------------------------------------------------------------------ */
/* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                       */
/* ------------------------------------------------------------------ */
        xorl    %r12d, %r12d            # i = 0
.Lp1_row:
        cmpq    %r15, %r12
        jge     .Lp2_setup
        movq    %r12, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %r13     # row = A + i*n
        vbroadcastsd    (%rdx,%r12,8), %ymm0    # broadcast u1[i]
        vbroadcastsd    (%r8,%r12,8), %ymm1     # broadcast u2[i]
        movq    %r15, %r11
        andq    $-4, %r11               # nv = n & ~3
        xorl    %r10d, %r10d            # j = 0
        .p2align 4
.Lp1_vec:
        cmpq    %r11, %r10
        jge     .Lp1_tail
        vmovupd (%rcx,%r10,8), %ymm2            # v1[j..j+3]
        vmulpd  %ymm0, %ymm2, %ymm2             # u1[i]*v1[j..]
        vaddpd  (%r13,%r10,8), %ymm2, %ymm2     # + A[i][j..]
        vmulpd  (%r9,%r10,8), %ymm1, %ymm3      # u2[i]*v2[j..]
        vaddpd  %ymm3, %ymm2, %ymm2             # + u2[i]*v2[j..]
        vmovupd %ymm2, (%r13,%r10,8)
        addq    $4, %r10
        jmp     .Lp1_vec
        .p2align 4
.Lp1_scal:
        cmpq    %r15, %r10
        jge     .Lp1_next
        vmovsd  (%rcx,%r10,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r13,%r10,8), %xmm2, %xmm2
        vmovsd  (%r9,%r10,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%r10,8)
        incq    %r10
        jmp     .Lp1_scal
.Lp1_next:
        incq    %r12
        jmp     .Lp1_row

/* ------------------------------------------------------------------ */
/* Phase 2 + 3: x[i] += beta * sum_j A[j][i]*y[j];  x[i] += z[i]       */
/* (vectorized across i in blocks of 4 => A[j][i..i+3] is contiguous)  */
/* ------------------------------------------------------------------ */
.Lp2_setup:
        movq    32(%rbp), %rbx          # y
        movq    24(%rbp), %r9           # x
        movq    40(%rbp), %rcx          # z
        movq    %r15, %rsi
        shlq    $3, %rsi                # stride = 8*n bytes
        movq    %r15, %r11
        andq    $-4, %r11               # vector i-bound
        vbroadcastsd    8(%rsp), %ymm3  # broadcast beta
        xorl    %r12d, %r12d            # i = 0
        .p2align 4
.Lp2_blk:
        cmpq    %r11, %r12
        jge     .Lp2_scalar
        movq    %r12, %rax
        leaq    (%r14,%rax,8), %r8      # A + i  (column base)
        movq    %rbx, %rdx              # y cursor
        vmovupd (%r9,%r12,8), %ymm0     # acc = x[i..i+3]
        xorl    %r10d, %r10d            # j = 0
.Lp2_j:
        cmpq    %r15, %r10
        jge     .Lp2_jend
        vbroadcastsd    (%rdx), %ymm2   # y[j]
        vmulpd  (%r8), %ymm3, %ymm1     # beta * A[j][i..i+3]
        vmulpd  %ymm2, %ymm1, %ymm1     # * y[j]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %rsi, %r8
        addq    $8, %rdx
        incq    %r10
        jmp     .Lp2_j
.Lp2_st:
        vaddpd  (%rcx,%r12,8), %ymm0, %ymm0     # x += z (phase 3)
        vmovupd %ymm0, (%r9,%r12,8)
        addq    $4, %r12
        jmp     .Lp2_blk
.Lp2_blk:
        jmp     .Lp2_st
.Lp2_scalar:                            # tail i's, scalar
        cmpq    %r15, %r12
        jge     .Lp4_start
        movq    %r12, %rax
        leaq    (%r14,%rax,8), %r8
        movq    %rbx, %rdx
        shlq    $3, %rsi                # (recompute stride)
        vmovsd  8(%rsp), %xmm2          # beta
        vmovsd  (%r9,%r12,8), %xmm0     # acc = x[i]
        xorl    %r10d, %r10d
        .p2align 4
.Lp2_sj:
        cmpq    %r15, %r10
        jge     .Lp2_sjend
        vmulsd  (%r8), %xmm2, %xmm1     # beta * A[j][i]
        vmulsd  (%rdx), %xmm1, %xmm1    # * y[j]
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rsi, %r8
        addq    $8, %rdx
        incq    %r10
        jmp     .Lp2_sj
        .p2align 4
.Lp2_sj:
        jmp     .Lp2_s2
.Lp2_s2:
        nop
.Lp2_sdone:
        jmp     .Lp2_s3
.Lp2_s3:
        vaddsd  (%rcx,%r12,8), %xmm0, %xmm0     # + z[i]
        vmovsd  %xmm0, (%r9,%r12,8)
        incq    %r12
        jmp     .Lp2_scalar

.Lp4_start:
        nop

/* ------------------------------------------------------------------ */
/* Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]                         */
/* ------------------------------------------------------------------ */
        movq    24(%rbp), %rdx          # x
        movq    16(%rbp), %r9           # w
        vbroadcastsd    (%rsp), %ymm3   # broadcast alpha
        movq    %r15, %r11
        andq    $-4, %r11               # nv = n & ~3
        xorl    %r12d, %r12d            # i = 0
        .p2align 4
.Lp4_i:
        cmpq    %r15, %r12
        jge     .Ldone
        movq    %r12, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %r8      # row = A + i*n
        vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator
        xorl    %r10d, %r10d            # j = 0
        .p2align 4
.Lp4_jv:
        cmpq    %r11, %r10
        jge     .Lp4_jt
        vmulpd  (%r8,%r10,8), %ymm3, %ymm1      # alpha * A[i][j..j+3]
        vmulpd  (%rdx,%r10,8), %ymm1, %ymm1     # * x[j..j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .Lp4_jv
.Lp4_tail:
        vxorpd  %xmm4, %xmm4, %xmm4     # scalar tail accumulator
        .p2align 4
.Lp4_jt:
        cmpq    %r15, %r10
        jge     .Lp4_fin
        vmulsd  (%r8,%r10,8), %xmm3, %xmm1      # alpha * A[i][j]
        vmulsd  (%rdx,%r10,8), %xmm1, %xmm1     # * x[j]
        vaddsd  %xmm1, %xmm4, %xmm4
        incq    %r10
        jmp     .Lp4_jt
.Lp4_fin:
        vextractf128    $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0             # [a0+a2, a1+a3]
        vpermilpd       $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0             # total in low lane
        vaddsd  %xmm4, %xmm0, %xmm0             # + scalar tail
        vaddsd  (%r9,%r12,8), %xmm0, %xmm0      # + w[i]
        vmovsd  %xmm0, (%r9,%r12,8)
        incq    %r12
        jmp     .Lp4_i

.Ldone:
        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver
