# mm3.S — GNU assembler, AT&T syntax, x86-64 System V
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B (ni x nk * nk x nj), F = C*D (nj x nm * nm x nl),
# and G = E*F (ni x nj * nj x nl), all row-major.
# E and F are used as scratch; G is the only checked output.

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
    pushq   %rsi            # save nj
    pushq   %rcx            # save nl
    pushq   %r8             # save nm
    pushq   %r9             # save E pointer
    # Stack layout now:
    #   0(%rsp)=E  8(%rsp)=nm 16(%rsp)=nl 24(%rsp)=nj
    #  32(%rsp)=r15 ... 72(%rsp)=rbx 80(%rsp)=return address
    #  88(%rsp)=A 96(%rsp)=B 104(%rsp)=F 112(%rsp)=C 120(%rsp)=D 128(%rsp)=G

    # ---- E = A * B : ni x nk * nk x nj ----
    movq    %rdi, %r11              # ni
    movq    %rsi, %rdi              # nj
    movq    %rdx, %rsi              # nk
    movq    88(%rsp), %rdx          # A
    movq    96(%rsp), %rcx          # B
    movq    %r9, %r8                # destination E
    call    .Lmatmul

    # ---- F = C * D : nj x nm * nm x nl ----
    movq    24(%rsp), %r11          # "ni"  = nj
    movq    16(%rsp), %rdi          # "nj"  = nl
    movq    8(%rsp), %rsi           # "nk"  = nm
    movq    112(%rsp), %rdx         # C
    movq    120(%rsp), %rcx         # D
    movq    104(%rsp), %r8          # destination F
    call    .Lmatmul

    # ---- G = E * F : ni x nj * nj x nl ----
    movq    24(%rsp), %r11          # "ni"      = nj (original)
    movq    16(%rsp), %rdi          # "nj"      = nl
    movq    %r11, %rsi              # "nk"      = nj (original)
    movq    0(%rsp), %rdx           # E
    movq    104(%rsp), %rcx         # F
    movq    128(%rsp), %r8          # destination G
    call    .Lmatmul

    addq    $32, %rsp               # discard saved ns/nm/nl/E slots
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
    salq    $3, %rcx                # n * 8 in bytes (row stride of B)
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
    # r9 has advanced by exactly n*8 bytes this pass; B row stride handled.
    incq    %rsi
    jmp     .Lk_loop
.Lk_done:
    incq    %r10
    cmpq    %rbx, %r10
    jb      .Li_loop
    vzeroupper
    ret
