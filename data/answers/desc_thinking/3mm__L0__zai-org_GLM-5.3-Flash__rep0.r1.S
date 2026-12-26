# mm3.S — GNU assembler, AT&T syntax, x86-64 System V
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B (ni x nk * nk x nj), F = C*D (nj x nm * nm x nl),
# and G = E*F (ni x nj * nj x nl), all row-major.

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi            # save ni
    pushq   %rsi            # save nj
    pushq   %rcx            # save nl
    pushq   %r8             # save nm
    pushq   %r9             # save E pointer
    # Stack layout after pushes (11 pushes = 88 bytes):
    #   0(%rsp)=E  8(%rsp)=nm 16(%rsp)=nl 24(%rsp)=nj 32(%rsp)=ni
    #  40(%rsp)=r15 48(%rsp)=r14 56(%rsp)=r13 64(%rsp)=r12
    #  72(%rsp)=rbp 80(%rsp)=rbx 88(%rsp)=return address
    #  96(%rsp)=A 104(%rsp)=B 112(%rsp)=F 120(%rsp)=C 128(%rsp)=D 136(%rsp)=G

    # ---- E = A * B : ni x nk * nk x nj ----
    movq    %r11, %r11              # placeholder (keeps symmetry)
    movq    32(%rsp), %r11          # m = ni
    movq    24(%rsp), %rdi          # n = nj
    movq    %rdx, %rsi              # p = nk
    movq    96(%rsp), %rdx          # A
    movq    104(%rsp), %rcx         # B
    movq    %r9, %r8                # destination E
    call    .Lmatmul

    # ---- F = C * D : nj x nm * nm x nl ----
    movq    24(%rsp), %r11          # m = nj
    movq    16(%rsp), %rdi          # n = nl
    movq    8(%rsp), %rsi           # p = nm
    movq    120(%rsp), %rdx         # C
    movq    128(%rsp), %rcx         # D
    movq    112(%rsp), %r8          # destination F
    call    .Lmatmul

    # ---- G = E * F : ni x nj * nj x nl ----
    movq    32(%rsp), %r11          # m = ni   (rows of E / rows of G)
    movq    16(%rsp), %rdi          # n = nl   (cols of F / cols of G)
    movq    24(%rsp), %rsi          # p = nj   (cols of E / rows of F)
    movq    0(%rsp), %rdx           # E
    movq    112(%rsp), %rcx         # F
    movq    136(%rsp), %r8          # destination G
    call    .Lmatmul

    addq    $40, %rsp               # discard saved ni/nj/nl/nm/E slots
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ---------------------------------------------------------------------------
# .Lmatmul : internal triple-loop matrix multiply (row-major)
#   Inputs:  %r11 = m  (rows of A / rows of C)
#            %rdi = n  (cols of A / cols of B / cols of C)
#            %rsi = p  (cols of A / rows of B)
#            %rdx = A  (m x p, row-major)
#            %rcx = B  (p x n, row-major)
#            %r8  = C  (m x n, row-major, output)
#   Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm/ymm regs.
#   Preserves: rbx, rbp, r12-r15 (saved by mm3).
# ---------------------------------------------------------------------------
.Lmatmul:
    movq    %r11, %rbx              # m
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # p
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # B
    movq    %r8,  %rbp              # C
    vxorpd  %ymm5, %ymm5, %ymm5     # constant 0.0 (vector and scalar)
    xorl    %r10d, %r10d            # i = 0
.Li_loop:
    # rowC = C + i*n  (byte offset i*n*8)
    movq    %r10, %rdi
    imulq   %r12, %rdi
    salq    $3, %rdi
    addq    %rbp, %rdi              # rdi = row C base
    # rowA = A + i*p
    movq    %r10, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r14, %rax              # rax = row A base

    # ---- zero the output row C[i][:] ----
    movq    %rdi, %rcx
    movq    %r12, %r9               # remaining count
.Lzero_vec:
    cmpq    $4, %r9
    jb      .Lzero_tail
    vmovupd %ymm5, (%rcx)
    addq    $32, %rcx
    subq    $4, %r9
    jmp     .Lzero_vec
.Lzero_tail:
    testq   %r9, %r9
    jz      .Lzero_done
    vmovsd  %xmm5, (%rcx)
    addq    $8, %rcx
    decq    %r9
    jmp     .Lzero_tail
.Lzero_done:

    # ---- k-loop: C[i][:] += A[i][k] * B[k][:] ----
    xorl    %esi, %esi              # k = 0
    movq    %r12, %rcx
    salq    $3, %rcx                # n * 8 bytes (row stride of B)
    movq    %r15, %r9               # r9 = B base, advances one row per k
.Lk_loop:
    cmpq    %r13, %rsi
    jae     .Lk_done
    vmovsd  (%rax), %xmm2           # scalar a = A[i][k]
    addq    $8, %rax
    vbroadcastsd %xmm2, %ymm0
    movq    %rdi, %rdx              # rdx = pointer into row C[i]
    movq    %r12, %r8               # j = n
.Lj_loop:
    cmpq    $4, %r8
    jb      .Lj_tail
    vmovupd (%rdx), %ymm1
    vmulpd  (%r9), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $32, %rdx
    addq    $32, %r9
    subq    $4, %r8
    jmp     .Lj_loop
.Lj_tail:
    testq   %r8, %r8
    jz      .Lj_done
    vmovsd  (%rdx), %xmm1
    vmulsd  (%r9), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    addq    $8, %r9
    decq    %r8
    jmp     .Lj_tail
.Lj_done:
    incq    %rsi
    jmp     .Lk_loop
.Lk_done:
    incq    %r10
    cmpq    %rbx, %r10
    jb      .Li_loop
    vzeroupper
    ret
