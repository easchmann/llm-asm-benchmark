# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D), using E (ni x nj) and F (nj x nl) as
# scratch space for the two intermediate products.
#
# Registers on entry (System V):
#   ni = rdi, nj = rsi, nk = rdx, nl = rcx, nm = r8, E = r9
#   A = 8(%rsp), B = 16(%rsp), F = 24(%rsp), C = 32(%rsp),
#   D = 40(%rsp), G = 48(%rsp)
# After pushing the 6 callee-saved registers, the stack arguments
# move up by 48 bytes.

    .text
    .globl mm3

# ---- generic triple-loop: X (p x q) = Y (p x r) * Z (r x q) ----
# \Xb, \Yb, \Zb : base addresses (register or memory operands)
# \preg         : p (register, only read)
# \rreg         : r (register, only read)
# \qreg         : q (register, only read)
# Uses: rbx = i, rbp = k, rax = j, r13 = &X[i][0], r14 = &Y[i][0],
#       r15 = &Z[k][0], r12 = Z base, r10 = q & -4, r11 = 8*q,
#       ymm0 = broadcast Y[i][k], ymm1/ymm2 temporaries.
# Each row of X is zeroed first (its initial contents are undefined);
# vector part: j < 4*(q/4), scalar tail: remaining j < q.
    .macro MATMUL Xb, Yb, Zb, preg, rreg, qreg
    mov     \Xb, %r13           # &X[0][0]
    mov     \Zb, %r12           # Z base
    xor     %ebx, %ebx          # i = 0
.Louter\@:
    # r14 = &Y[i][0] = Y + i * 8 * r
    mov     \Yb, %r14
    mov     %rbx, %rax
    imul    \rreg, %rax
    shl     $3, %rax
    add     %rax, %r14
    # r11 = 8 * q (row stride of X and Z)
    mov     \qreg, %r11
    shl     $3, %r11
    # ---- zero row i of X ----
    vxorps  %ymm1, %ymm1, %ymm1
    xor     %eax, %eax
.Lzv\@:
    cmp     %r10, %rax
    jae     .Lzs\@
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lzv\@
.Lzs\@:
    cmp     \qreg, %rax
    jae     .Lzdone\@
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .Lzs\@
.Lzdone\@:
    # ---- accumulate over k ----
    xor     %ebp, %ebp          # k = 0
    mov     %r12, %r15          # &Z[k][0]
.Lk\@:
    cmp     \rreg, %rbp
    jae     .Lkdone\@
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xor     %eax, %eax          # j = 0 (vector part)
.Ljv\@:
    cmp     %r10, %rax
    jae     .Ljt\@
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  (%r15,%rax,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Ljv\@
.Ljt\@:
    cmp     \qreg, %rax
    jae     .Ljdone\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .Ljt\@
.Ljdone\@:
    add     %r11, %r15          # next row of Z
    inc     %rbp
    jmp     .Lk\@
.Lkdone\@:
    add     %r11, %r13          # next row of X
    inc     %rbx
    cmp     \preg, %rbx
    jb      .Louter\@
    .endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- E = A * B : p = ni (rdi), r = nk (rdx), q = nj (rsi) ----
    mov     %rsi, %r10
    and     $-4, %r10
    MATMUL  %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

    # ---- F = C * D : p = nj (rsi), r = nm (r8), q = nl (rcx) ----
    mov     %rcx, %r10
    and     $-4, %r10
    MATMUL  72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

    # ---- G = E * F : p = ni (rdi), r = nj (rsi), q = nl (rcx) ----
    MATMUL  96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
