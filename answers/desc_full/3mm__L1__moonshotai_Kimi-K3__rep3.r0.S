# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
#   F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
#   G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
#
# SysV args:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#             16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %r9                     # save E pointer at -48(%rbp)

        movq    %rdi, %rbx              # rbx = ni
        movq    %rsi, %r12              # r12 = nj
        movq    %rdx, %r13              # r13 = nk
        movq    %rcx, %r14              # r14 = nl
        movq    %r8,  %r15              # r15 = nm

#==================== E = A * B ====================#
# M = ni (rbx), N = nj (r12), K = nk (r13), X = A, Y = B, OUT = E
        movq    16(%rbp), %r8           # X = A
        movq    24(%rbp), %rdi          # Y = B
        movq    -48(%rbp), %r9          # OUT = E
        xorq    %r10, %r10              # i = 0
.Le_i:
        cmpq    %rbx, %r10
        jge     .Le_done
        movq    %r10, %rax
        imulq   %r13, %rax
        leaq    (%r8,%rax,8), %r11      # Xrow = A + i*nk
        movq    %r10, %rax
        imulq   %r12, %rax
        leaq    (%r9,%rax,8), %rsi      # OUTrow = E + i*nj
        xorq    %rdx, %rdx              # j = 0
.Le_j:
        cmpq    %r12, %rdx
        jge     .Le_ni
        leaq    8(%rdx), %rax
        cmpq    %r12, %rax
        jg      .Le_t4
        # ---- 8 columns at once ----
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rcx, %rcx              # k = 0
        leaq    (%rdi,%rdx,8), %rax     # &B[0][j]
.Le_k8:
        cmpq    %r13, %rcx
        jge     .Le_k8d
        vbroadcastsd (%r11,%rcx,8), %ymm1
        vmovupd (%rax), %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm4, %ymm4
        leaq    (%rax,%r12,8), %rax     # next row of B
        incq    %rcx
        jmp     .Le_k8
.Le_k8d:
        vmovupd %ymm0, (%rsi,%rdx,8)
        vmovupd %ymm4, 32(%rsi,%rdx,8)
        addq    $8, %rdx
        jmp     .Le_j
.Le_t4:
        leaq    4(%rdx), %rax
        cmpq    %r12, %rax
        jg      .Le_sc
        # ---- 4 columns at once ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax
.Le_k4:
        cmpq    %r13, %rcx
        jge     .Le_k4d
        vbroadcastsd (%r11,%rcx,8), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        leaq    (%rax,%r12,8), %rax
        incq    %rcx
        jmp     .Le_k4
.Le_k4d:
        vmovupd %ymm0, (%rsi,%rdx,8)
        addq    $4, %rdx
        jmp     .Le_j
.Le_sc:
        # ---- scalar tail, one column ----
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax
.Le_ks:
        cmpq    %r13, %rcx
        jge     .Le_ksd
        vmovsd  (%r11,%rcx,8), %xmm1
        vmulsd  (%rax), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        leaq    (%rax,%r12,8), %rax
        incq    %rcx
        jmp     .Le_ks
.Le_ksd:
        vmovsd  %xmm0, (%rsi,%rdx,8)
        incq    %rdx
        jmp     .Le_j
.Le_ni:
        incq    %r10
        jmp     .Le_i
.Le_done:

#==================== F = C * D ====================#
# M = nj (r12), N = nl (r14), K = nm (r15), X = C, Y = D, OUT = F
        movq    40(%rbp), %r8           # X = C
        movq    48(%rbp), %rdi          # Y = D
        movq    32(%rbp), %r9           # OUT = F
        xorq    %r10, %r10              # i = 0
.Lf_i:
        cmpq    %r12, %r10
        jge     .Lf_done
        movq    %r10, %rax
        imulq   %r15, %rax
        leaq    (%r8,%rax,8), %r11      # Xrow = C + i*nm
        movq    %r10, %rax
        imulq   %r14, %rax
        leaq    (%r9,%rax,8), %rsi      # OUTrow = F + i*nl
        xorq    %rdx, %rdx              # j = 0
.Lf_j:
        cmpq    %r14, %rdx
        jge     .Lf_ni
        leaq    8(%rdx), %rax
        cmpq    %r14, %rax
        jg      .Lf_t4
        # ---- 8 columns at once ----
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax     # &D[0][j]
.Lf_k8:
        cmpq    %r15, %rcx
        jge     .Lf_k8d
        vbroadcastsd (%r11,%rcx,8), %ymm1
        vmovupd (%rax), %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm4, %ymm4
        leaq    (%rax,%r14,8), %rax     # next row of D
        incq    %rcx
        jmp     .Lf_k8
.Lf_k8d:
        vmovupd %ymm0, (%rsi,%rdx,8)
        vmovupd %ymm4, 32(%rsi,%rdx,8)
        addq    $8, %rdx
        jmp     .Lf_j
.Lf_t4:
        leaq    4(%rdx), %rax
        cmpq    %r14, %rax
        jg      .Lf_sc
        # ---- 4 columns at once ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax
.Lf_k4:
        cmpq    %r15, %rcx
        jge     .Lf_k4d
        vbroadcastsd (%r11,%rcx,8), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        leaq    (%rax,%r14,8), %rax
        incq    %rcx
        jmp     .Lf_k4
.Lf_k4d:
        vmovupd %ymm0, (%rsi,%rdx,8)
        addq    $4, %rdx
        jmp     .Lf_j
.Lf_sc:
        # ---- scalar tail, one column ----
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax
.Lf_ks:
        cmpq    %r15, %rcx
        jge     .Lf_ksd
        vmovsd  (%r11,%rcx,8), %xmm1
        vmulsd  (%rax), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        leaq    (%rax,%r14,8), %rax
        incq    %rcx
        jmp     .Lf_ks
.Lf_ksd:
        vmovsd  %xmm0, (%rsi,%rdx,8)
        incq    %rdx
        jmp     .Lf_j
.Lf_ni:
        incq    %r10
        jmp     .Lf_i
.Lf_done:

#==================== G = E * F ====================#
# M = ni (rbx), N = nl (r14), K = nj (r12), X = E, Y = F, OUT = G
        movq    -48(%rbp), %r8          # X = E
        movq    32(%rbp), %rdi          # Y = F
        movq    56(%rbp), %r9           # OUT = G
        xorq    %r10, %r10              # i = 0
.Lg_i:
        cmpq    %rbx, %r10
        jge     .Lg_done
        movq    %r10, %rax
        imulq   %r12, %rax
        leaq    (%r8,%rax,8), %r11      # Xrow = E + i*nj
        movq    %r10, %rax
        imulq   %r14, %rax
        leaq    (%r9,%rax,8), %rsi      # OUTrow = G + i*nl
        xorq    %rdx, %rdx              # j = 0
.Lg_j:
        cmpq    %r14, %rdx
        jge     .Lg_ni
        leaq    8(%rdx), %rax
        cmpq    %r14, %rax
        jg      .Lg_t4
        # ---- 8 columns at once ----
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax     # &F[0][j]
.Lg_k8:
        cmpq    %r12, %rcx
        jge     .Lg_k8d
        vbroadcastsd (%r11,%rcx,8), %ymm1
        vmovupd (%rax), %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm4, %ymm4
        leaq    (%rax,%r14,8), %rax     # next row of F
        incq    %rcx
        jmp     .Lg_k8
.Lg_k8d:
        vmovupd %ymm0, (%rsi,%rdx,8)
        vmovupd %ymm4, 32(%rsi,%rdx,8)
        addq    $8, %rdx
        jmp     .Lg_j
.Lg_t4:
        leaq    4(%rdx), %rax
        cmpq    %r14, %rax
        jg      .Lg_sc
        # ---- 4 columns at once ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax
.Lg_k4:
        cmpq    %r12, %rcx
        jge     .Lg_k4d
        vbroadcastsd (%r11,%rcx,8), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        leaq    (%rax,%r14,8), %rax
        incq    %rcx
        jmp     .Lg_k4
.Lg_k4d:
        vmovupd %ymm0, (%rsi,%rdx,8)
        addq    $4, %rdx
        jmp     .Lg_j
.Lg_sc:
        # ---- scalar tail, one column ----
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rcx, %rcx
        leaq    (%rdi,%rdx,8), %rax
.Lg_ks:
        cmpq    %r12, %rcx
        jge     .Lg_ksd
        vmovsd  (%r11,%rcx,8), %xmm1
        vmulsd  (%rax), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        leaq    (%rax,%r14,8), %rax
        incq    %rcx
        jmp     .Lg_ks
.Lg_ksd:
        vmovsd  %xmm0, (%rsi,%rdx,8)
        incq    %rdx
        jmp     .Lg_j
.Lg_ni:
        incq    %r10
        jmp     .Lg_i
.Lg_done:

        vzeroupper
        addq    $8, %rsp                # discard saved E slot
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
