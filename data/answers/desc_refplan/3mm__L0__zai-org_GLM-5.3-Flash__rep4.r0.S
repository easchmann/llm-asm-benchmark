# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64:
#   ni=%rdi nj=%rsi nk=%rdx nl=%rcx nm=%r8 E=%r9
#   A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)
#
# Computes E = A*B (ni x nj), F = C*D (nj x nl), G = E*F (ni x nl).
# E and F are fully overwritten first, so undefined initial contents and
# their use as scratch are fine.

    .text
    .globl mm3
    .type   mm3, @function
    .p2align 4
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Stack args are now 48 bytes higher:
    # A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp)

    # E = A * B: p=ni, r=nk, q=nj
    MATMUL  %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)
    # F = C * D: p=nj, r=nm, q=nl
    MATMUL  %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)
    # G = E * F: p=ni, r=nj, q=nl
    MATMUL  %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   mm3, .-mm3

# ---------------------------------------------------------------------
# MATMUL limitreg, qreg, rreg, Xreg, Ysrc, Zsrc
#
# Computes X (p x q) = Y (p x r) * Z (r x q), all row-major.
#   limitreg : p (number of rows of X and Y)
#   qreg     : q (number of columns of X and Z)
#   rreg     : r (number of columns of Y / rows of Z)
#   Xreg     : base address of X (may be memory operand or register)
#   Ysrc     : base address of Y
#   Zsrc     : base address of Z
#
# Register usage inside the macro:
#   %rbx  row index i
#   %r13  points at row i of X (advances 8*q per row)
#   %r14  points at row i of Y (advances 8*r per row)
#   %rbp  inner index k
#   %r15  points at current row of Z (resets to Z per i, advances 8*q)
#   %r12  start of Z
#   %rax  column index j / temp
#   %r10  q & -4 (length of the vectorizable part of a row)
#   %ymm0 broadcast of Y[i][k], %ymm1/%ymm2 temporaries
# ---------------------------------------------------------------------
.macro MATMUL limitreg, qreg, rreg, Xreg, Ysrc, Zsrc
    mov     \Ysrc, %r14
    mov     \Zsrc, %r12
    mov     \Xreg, %r13
    mov     \qreg, %rax
    and     $-4, %rax
    mov     %rax, %r10
    xor     %ebx, %ebx
.Louter\@:
    # ---- zero row i of X (its initial contents are undefined) ----
    vxorps  %ymm1, %ymm1, %ymm1
    xor     %eax, %eax
.Lzvec\@:
    cmp     %r10, %rax
    jae     .Lztail\@
    vmovaps %ymm1, (%r13, %rax, 8)
    add     $4, %rax
    jmp     .Lzvec\@
.Lztail\@:
    cmp     \qreg, %rax
    jae     .Lzdone\@
    vmovsd  %xmm1, (%r13, %rax, 8)
    inc     %rax
    jmp     .Lztail\@
.Lzdone\@:
    # ---- accumulate row i of X over k ----
    mov     %r12, %r15
    xor     %ebp, %ebp
.Lkloop\@:
    cmp     \rreg, %rbp
    jae     .Lkdone\@
    vbroadcastsd (%r14, %rbp, 8), %ymm0
    xor     %eax, %eax
.Ljvec\@:
    cmp     %r10, %rax
    jae     .Ljtail\@
    vmovupd (%r15, %rax, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13, %rax, 8), %ymm1, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    add     $4, %rax
    jmp     .Ljvec\@
.Ljtail\@:
    cmp     \qreg, %rax
    jae     .Ljdone\@
    vmovsd  (%r15, %rax, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13, %rax, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rax, 8)
    inc     %rax
    jmp     .Ljtail\@
.Ljdone\@:
    lea     (%r15, \qreg, 8), %r15
    inc     %rbp
    jmp     .Lkloop\@
.Lkdone\@:
    lea     (%r14, \rreg, 8), %r14
    lea     (%r13, \qreg, 8), %r13
    inc     %rbx
    cmp     \limitreg, %rbx
    jb      .Louter\@
.endm
