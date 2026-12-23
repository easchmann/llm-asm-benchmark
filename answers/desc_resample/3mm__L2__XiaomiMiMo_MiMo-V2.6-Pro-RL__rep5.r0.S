# mm3 : G = (A*B)*(C*D)   with row-major double matrices
#
#   A : ni x nk      B : nk x nj      E : ni x nj  (scratch)
#   C : nj x nm      D : nm x nl      F : nj x nl  (scratch)
#   G : ni x nl   (output)
#
# The three products are computed in turn with a vectorised (AVX,
# 256 bit / 4 doubles) "stream over one column of the result" kernel:
#
#     for i :  for k :  for j :  R[i][j] += X[i][k] * Y[k][j]
#
# System V AMD64 ABI:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   stack: A, B, F, C, D, G   (in this order)

        .text

# --------------------------------------------------------------------
# Kernel macro (expanded three times):
#
#   R : nrow x cols   :=   X : nrow x ninner   *   Y : ninner x cols
#
# In :  r12 = nrow, r13 = ninner, r14 = cols,
#       r15 = X base, r10 = Y base, r11 = R base
# Out:  memory at R
# Clobbers: rax rbx rcx rdx rsi rdi rbp r8 r9 ymm0 ymm1 ymm8
# (no calls, no stack traffic besides the local frame)
# --------------------------------------------------------------------
        .macro  MM_KERNEL
        movq    %r12, %rax              # rows left
        movq    %r15, %rbx              # -> current row of X
        movq    %r11, %rbp              # -> current row of R

1:      # ---- zero the output row (R[i][0 .. cols-1]) ----
        movq    %rbp, %rdi
        movq    %r14, %rdx              # elements left
        vxorpd  %ymm0, %ymm0, %ymm0
2:      cmpq    $8, %rdx
        jb      3f
        vmovupd %ymm0,    (%rdi)        # 8 doubles per round
        vmovupd %ymm0,  32(%rdi)
        addq    $64, %rdi
        subq    $8, %rdx
        jmp     2b
3:      cmpq    $4, %rdx
        jb      4f
        vmovupd %ymm0,    (%rdi)        # 4 doubles
        addq    $32, %rdi
        subq    $4, %rdx
4:      testq   %rdx, %rdx              # 0..3 remaining
        jz      6f
5:      movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jnz     5b

        # ---- for k = 0 .. ninner-1 :  R[i][*] += X[i][k] * Y[k][*] ----
6:      movq    %r13, %rcx              # k counter
        movq    %r10, %rsi              # -> current row of Y
7:      vbroadcastsd (%rbx), %ymm8      # v = X[i][k] broadcast to 4 lanes
        movq    %rbp, %rdi              # dest = R row
        movq    %rsi, %r9               # src  = Y row
        movq    %r14, %rdx              # elements left

8:      cmpq    $8, %rdx                # ---- 8 doubles per round ----
        jb      10f
        vmulpd   (%r9), %ymm8, %ymm0
        vaddpd   (%rdi), %ymm0, %ymm0
        vmovupd  %ymm0,    (%rdi)
        vmulpd  32(%r9), %ymm8, %ymm1
        vaddpd  32(%rdi), %ymm1, %ymm1
        vmovupd  %ymm1,  32(%rdi)
        addq    $64, %rdi
        addq    $64, %r9
        subq    $8, %rdx
        jmp     8b

10:     cmpq    $4, %rdx                # ---- 4 doubles ----
        jb      11f
        vmulpd   (%r9), %ymm8, %ymm0
        vaddpd   (%rdi), %ymm0, %ymm0
        vmovupd  %ymm0,   (%rdi)
        addq    $32, %rdi
        addq    $32, %r9
        subq    $4, %rdx

11:     testq   %rdx, %rdx              # ---- 0..3 doubles left ----
        jz      13f
12:     vmulsd  (%r9), %xmm8, %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %r9
        decq    %rdx
        jnz     12b

        # next k : advance X and Y row pointers
13:     addq    $8, %rbx                # X[i][k+1]
        leaq    (%rsi,%r14,8), %rsi     # Y[k+1]
        decq    %rcx
        jnz     7b

        # next row : R[i+1] ; rbx already points at X[i+1]
        leaq    (%rbp,%r14,8), %rbp
        decq    %rax
        jnz     1b
        .endm

# ------------------------------------------------------------------
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        # callee-saved registers used below + local argument copy
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbp
        pushq   %rbx
        subq    $48, %rsp

        movq    %rdi,   0(%rsp)         # ni
        movq    %rsi,   8(%rsp)         # nj
        movq    %rdx,  16(%rsp)         # nk
        movq    %rcx,  24(%rsp)         # nl
        movq    %r8,   32(%rsp)         # nm
        movq    %r9,   40(%rsp)         # E
        #   104 .. 144(%rsp) : A, B, F, C, D, G  (unchanged stack args)

        # ================= E = A * B  (ni x nk) * (nk x nj) =================
        movq     0(%rsp), %r12          # nrow   = ni
        movq    16(%rsp), %r13          # ninner = nk
        movq     8(%rsp), %r14          # cols   = nj
        movq   104(%rsp), %r15          # X = A
        movq   112(%rsp), %r10          # Y = B
        movq    40(%rsp), %r11          # R = E
        MM_KERNEL

        # ================= F = C * D  (nj x nm) * (nm x nl) =================
        movq     8(%rsp), %r12          # nrow   = nj
        movq    32(%rsp), %r13          # ninner = nm
        movq    24(%rsp), %r14          # cols   = nl
        movq   128(%rsp), %r15          # X = C
        movq   136(%rsp), %r10          # Y = D
        movq   120(%rsp), %r11          # R = F
        MM_KERNEL

        # ================= G = E * F  (ni x nj) * (nj x nl) =================
        movq     0(%rsp), %r12          # nrow   = ni
        movq     8(%rsp), %r13          # ninner = nj
        movq    24(%rsp), %r14          # cols   = nl
        movq    40(%rsp), %r15          # X = E
        movq   120(%rsp), %r10          # Y = F
        movq   144(%rsp), %r11          # R = G
        MM_KERNEL

        vzeroupper

        addq    $48, %rsp
        popq    %rbx
        popq    %rbp
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
