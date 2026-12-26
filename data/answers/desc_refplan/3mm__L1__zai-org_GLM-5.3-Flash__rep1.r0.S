# mm3 - computes G = (A*B) * (C*D) using E and F as scratch space.
#
# Products performed:
#   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
#   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
#   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
#
# GNU assembler, AT&T syntax, x86-64 System V.

    .text
    .globl mm3
    .type  mm3, @function

# Macro for one product X = Y * Z
#   qreg : register holding q (number of columns of X and Z)
#   rreg : register holding r (inner dimension, columns of Y)
#   preg : register holding p (number of rows of X and Y)
#   xsrc : X base pointer (memory operand or register)
#   ysrc : Y base pointer (memory operand or register)
#   zsrc : Z base pointer (memory operand)
#
# Loop registers:
#   rbx = i, r13 = row i of X, r14 = row i of Y,
#   rbp = k, r15 = row k of Z, r12 = Z base,
#   rax = j, r10 = q & -4, ymm0 = broadcast of Y[i][k], ymm1/ymm2 temps.
.macro PROD qreg, rreg, preg, xsrc, ysrc, zsrc
    mov    \xsrc, %r13                    # X base -> r13
    mov    \ysrc, %r14                    # Y base -> r14
    mov    \zsrc, %r12                    # Z base -> r12
    mov    \qreg, %r10
    and    $-4, %r10                      # r10 = q & -4 (vector part length)
    xor    %ebx, %ebx                     # i = 0
1:  # ---- zero row i of X ----
    vxorps %ymm1, %ymm1, %ymm1
    xor    %eax, %eax                     # j = 0
2:  cmp    %r10, %rax
    jae    3f
    vmovups %ymm1, (%r13,%rax,8)
    add    $4, %rax
    jmp    2b
3:  cmp    \qreg, %rax                    # scalar tail
    jae    4f
    vmovsd %xmm1, (%r13,%rax,8)
    inc    %rax
    jmp    3b
4:  # ---- k loop ----
    mov    %r12, %r15                     # Z row pointer back to row 0
    xor    %ebp, %ebp                     # k = 0
5:  cmp    \rreg, %rbp
    jae    8f
    vbroadcastsd (%r14,%rbp,8), %ymm0      # Y[i][k]
    xor    %eax, %eax                     # j = 0
6:  cmp    %r10, %rax                     # vector part: 4 columns at a time
    jae    7f
    vmovups (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%r13,%rax,8), %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)
    add    $4, %rax
    jmp    6b
7:  cmp    \qreg, %rax                    # scalar tail
    jae    9f
    vmovsd (%r15,%rax,8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc    %rax
    jmp    7b
9:  lea    (%r15,\qreg,8), %r15           # next row of Z
    inc    %rbp
    jmp    5b
8:  # ---- next row i ----
    lea    (%r13,\qreg,8), %r13           # next row of X
    lea    (%r14,\rreg,8), %r14           # next row of Y
    inc    %rbx
    cmp    \preg, %rbx
    jb     1b
.endm

mm3:
# System V: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9,
#           A=8(%rsp), B=16(%rsp), F=24(%rsp), C=32(%rsp), D=40(%rsp), G=48(%rsp)
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
# After 6 pushes (48 bytes): A=56(%rsp), B=64, F=72, C=80, D=88, G=96

# Product 1: E = A * B   (p=ni, r=nk, q=nj)
    PROD   %rsi, %rdx, %rdi, %r9, 56(%rsp), 64(%rsp)

# Product 2: F = C * D   (p=nj, r=nm, q=nl)
    PROD   %rcx, %r8, %rsi, 72(%rsp), 80(%rsp), 88(%rsp)

# Product 3: G = E * F   (p=ni, r=nj, q=nl)
    PROD   %rcx, %rsi, %rdi, 96(%rsp), %r9, 72(%rsp)

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    vzeroupper
    ret
    .size  mm3, .-mm3
