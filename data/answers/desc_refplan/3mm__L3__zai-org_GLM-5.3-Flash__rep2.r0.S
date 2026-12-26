# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# E = A*B  (ni x nj = (ni x nk) * (nk x nj))
# F = C*D  (nj x nl = (nj x nm) * (nm x nl))
# G = E*F  (ni x nl = (ni x nj) * (nj x nl))

    .text
    .globl  mm3
    .p2align 4

# ---------------------------------------------------------------
# MATMUL X, Y, Z, P, Q, R, Suf
#   Computes X(p x q) = Y(p x r) * Z(r x q), row major.
#   X, Y, Z : pointer operands (register or rsp-relative memory)
#   P, Q, R : stack slots (offsets from %rsp) holding p, q, r
#   Suf     : unique label suffix
# Register usage:
#   r11 = rows of X remaining      r10 = q & -4 (vector bound)
#   rdi = q & 3 (scalar tail cnt)  rdx = strideX = 8*q
#   rsi = strideY = 8*r            r12 = Z base
#   r13 = current row of X         r14 = current row of Y
#   r15 = current row of Z         rbp = k counter (0..r-1)
#   rax = column index j           rcx = 0 (for zero-fill)
#   ymm0 = broadcast Y[i][k], ymm2 = data temp
# ---------------------------------------------------------------
.macro MATMUL X, Y, Z, P, Q, R, Suf
    movq    \P(%rsp), %r11         # r11 = p (rows of X)
    movq    \Q(%rsp), %rdx         # rdx = q
    movq    %rdx, %r10
    andq    $-4, %r10              # r10 = q & ~3 (vector length)
    movq    %rdx, %rdi
    andq    $3, %rdi               # rdi = q & 3 (scalar tail length)
    salq    $3, %rdx               # rdx = 8*q (row stride of X and Z)
    movq    \R(%rsp), %rsi
    salq    $3, %rsi               # rsi = 8*r (row stride of Y)
    movq    \X, %r13               # r13 = X base
    movq    \Y, %r14               # r14 = Y base
    movq    \Z, %r12               # r12 = Z base
    xorl    %ecx, %ecx             # rcx = 0
.Lrow\Suf:
    vpxor   %xmm0, %xmm0, %xmm0    # ymm0 = 0 for zeroing this row
    xorl    %eax, %eax             # j = 0
.Lzv\Suf:                          # zero vector part of row i of X
    cmpq    %r10, %rax
    jae     .Lzt\Suf
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzv\Suf
.Lzt\Suf:                          # zero scalar tail of row i of X
    testl   %edi, %edi
    jz      .Lzd\Suf
.Lzt2\Suf:
    movq    %rcx, (%r13,%rax,8)
    incq    %rax
    decl    %edi
    jnz     .Lzt2\Suf
.Lzd\Suf:
    movq    %r12, %r15             # r15 = Z base (row k = 0)
    movq    \R(%rsp), %rbp         # rbp = r (k counter)
.Lk\Suf:
    vbroadcastsd (%r14), %ymm0     # ymm0 = Y[i][k]
    xorl    %eax, %eax             # j = 0
.Lv\Suf:                           # vector part: j < q & ~3, 4 cols/iter
    cmpq    %r10, %rax
    jae     .Lvt\Suf
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2    # Y[i][k] * Z[k][j..j+3]
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)   # X[i][j..j+3] += product
    addq    $4, %rax
    jmp     .Lv\Suf
.Lvt\Suf:                          # scalar tail: j = q&~3 .. q-1
    testl   %edi, %edi
    jz      .Lvd\Suf
.Lvt2\Suf:
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    decl    %edi
    jnz     .Lvt2\Suf
.Lvd\Suf:
    addq    %rdx, %r15             # next row of Z
    decl    %ebp
    jnz     .Lk\Suf
    addq    %rdx, %r13             # next row of X
    addq    %rsi, %r14             # next row of Y
    decl    %r11d
    jnz     .Lrow\Suf
.endm

mm3:
    # save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp              # local slots for the five sizes
    # spill sizes so each product can reload them freely:
    #   0(%rsp)=ni  8(%rsp)=nj  16(%rsp)=nk  24(%rsp)=nl  32(%rsp)=nm
    movq    %rdi, (%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8, 32(%rsp)
    # stack arguments (entry rsp+8..rsp+48, now shifted by 88):
    #   A = 96(%rsp)  B = 104(%rsp)  F = 112(%rsp)
    #   C = 120(%rsp) D = 128(%rsp)  G = 136(%rsp)
    # E stays in %r9 throughout.

    MATMUL  %r9, 96(%rsp), 104(%rsp), 0, 8, 16, a        # E = A (ni x nk) * B (nk x nj)
    MATMUL  112(%rsp), 120(%rsp), 128(%rsp), 8, 24, 32, b # F = C (nj x nm) * D (nm x nl)
    MATMUL  136(%rsp), %r9, 112(%rsp), 0, 24, 8, c       # G = E (ni x nj) * F (nj x nl)

    addq    $40, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
