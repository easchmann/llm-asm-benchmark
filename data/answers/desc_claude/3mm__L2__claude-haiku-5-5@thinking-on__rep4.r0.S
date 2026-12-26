# mm3: G = (A*B)*(C*D)
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Uses SSE2 scalar double operations only. No calls are made.

        .text
        .globl  mm3
        .type   mm3, @function

# matmul kernel (register-based, no arguments):
#   Out[R x CN] = X[R x K] * Y[K x CN]   (row-major, Out is zeroed first)
#   r12 = R, r13 = K, r14 = CN
#   r15 = X base, rbx = Y base, rbp = Out base
#   Scratch: rax, rcx, rdx, r10, r11, xmm0, xmm1
.macro MATMUL
    # zero Out: total = R*CN
    movq    %r12, %r10
    imulq   %r14, %r10
    xorq    %rax, %rax
10:
    cmpq    %r10, %rax
    jge     11f
    movq    $0, (%rbp,%rax,8)
    incq    %rax
    jmp     10b
11:
    xorq    %rax, %rax              # r = 0
20:
    cmpq    %r12, %rax
    jge     29f
    xorq    %rcx, %rcx              # k = 0
30:
    cmpq    %r13, %rcx
    jge     39f
    # x = X[r*K + k]
    movq    %rax, %r10
    imulq   %r13, %r10
    addq    %rcx, %r10
    movsd   (%r15,%r10,8), %xmm0
    # r11 = k*CN
    movq    %rcx, %r11
    imulq   %r14, %r11
    xorq    %rdx, %rdx              # c = 0
40:
    cmpq    %r14, %rdx
    jge     49f
    # xmm1 = x * Y[k*CN + c]
    movq    %r11, %r10
    addq    %rdx, %r10
    movsd   (%rbx,%r10,8), %xmm1
    mulsd   %xmm0, %xmm1
    # Out[r*CN + c] += xmm1
    movq    %rax, %r10
    imulq   %r14, %r10
    addq    %rdx, %r10
    addsd   (%rbp,%r10,8), %xmm1
    movsd   %xmm1, (%rbp,%r10,8)
    incq    %rdx
    jmp     40b
49:
    incq    %rcx
    jmp     30b
39:
    incq    %rax
    jmp     20b
29:
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save sizes and E on the local frame.
    # 0: ni  8: nj  16: nk  24: nl  32: nm  40: E
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)

    # Stack arguments (shifted by 96 bytes of pushes/frame):
    # A at 104, B at 112, F at 120, C at 128, D at 136, G at 144

    # Phase 1: E = A * B   ( ni x nk ) * ( nk x nj )
    movq    0(%rsp), %r12           # R  = ni
    movq    16(%rsp), %r13          # K  = nk
    movq    8(%rsp), %r14           # CN = nj
    movq    104(%rsp), %r15         # X  = A
    movq    112(%rsp), %rbx         # Y  = B
    movq    40(%rsp), %rbp          # Out = E
    MATMUL

    # Phase 2: F = C * D   ( nj x nm ) * ( nm x nl )
    movq    8(%rsp), %r12           # R  = nj
    movq    32(%rsp), %r13          # K  = nm
    movq    24(%rsp), %r14          # CN = nl
    movq    128(%rsp), %r15         # X  = C
    movq    136(%rsp), %rbx         # Y  = D
    movq    120(%rsp), %rbp         # Out = F
    MATMUL

    # Phase 3: G = E * F   ( ni x nj ) * ( nj x nl )
    movq    0(%rsp), %r12           # R  = ni
    movq    8(%rsp), %r13          # K  = nj
    movq    24(%rsp), %r14          # CN = nl
    movq    40(%rsp), %r15          # X  = E
    movq    120(%rsp), %rbx         # Y  = F
    movq    144(%rsp), %rbp         # Out = G
    MATMUL

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
