.text
.globl mm3
.type mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Local vars:
    # rsp+0: ni, rsp+8: nj, rsp+16: nk, rsp+24: nl, rsp+32: nm, rsp+40: E
    # Matrix ptrs in regs: rbx=A, r11=B, r10=F, r12=C, r13=D, r14=G
    # orig_rsp = rsp + 96, so:
    # A=rsp+96, B=rsp+104, F=rsp+112, C=rsp+120, D=rsp+128, G=rsp+136

    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)

    movq    96(%rsp), %rbx
    movq    104(%rsp), %r11
    movq    112(%rsp), %r10
    movq    120(%rsp), %r12
    movq    128(%rsp), %r13
    movq    136(%rsp), %r14

    # ===== Phase 1: E = A * B =====
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # ni = 0(%rsp), nj = 8(%rsp), nk = 16(%rsp)
    movq    0(%rsp), %r15     # r15 = ni
    movq    8(%rsp), %rax      # rax = nj
    movq    16(%rsp), %rcx     # rcx = nk

    xorl    %ebp, %ebp         # i
.L1_i:
    cmpl    %r15, %ebp
    jge     .L1_done
    # Precompute E row pointer: E + i*nj
    imull   %eax, %ebp, %r10   # r10 = i*nj (clobbers F ptr, ok)
    leaq    (%r9, %r10, 8), %r10  # r10 = &E[i][0]
    # Zero row
    xorl    %esi, %esi
.L1_zero:
    cmpl    %rax, %esi
    jge     .L1_zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r10, %rsi, 8)
    incq    %rsi
    jmp     .L1_zero
.L1_zd:
    # k loop
    xorl    %esi, %esi
.L1_k:
    cmpl    %rcx, %esi
    jge     .L1_ie
    # A[i][k]
    imull   %rcx, %ebp, %r8    # r8 = i*nk
    leaq    (%rbx, %r8, 8), %r8
    leaq    (%r8, %rsi, 8), %r8
    movsd   0(%r8), %xmm0      # xmm0 = A[i][k]
    # j loop
    xorl    %edx, %edx
.L1_j:
    cmpl    %rax, %edx
    jge     .L1_kn
    # B[k][j] = B + k*nj + j
    imull   %rax, %esi, %r8
    leaq    (%r11, %r8, 8), %r8
    leaq    (%r8, %rdx, 8), %r8
    movsd   0(%r8), %xmm1
    mulsd   %xmm1, %xmm0
    # E[i][j] += xmm0
    # E[i][j] = r10 + j*8
    addsd   0(%r10, %rdx, 8), %xmm0
    movsd   %xmm0, 0(%r10, %rdx, 8)
    incq    %rdx
    jmp     .L1_jn
.L1_kn:
    incq    %rsi
    jmp     .L1_k
.L1_ie:
    incq    %ebp
    jmp     .L1_i
.L1_done:

    # ===== Phase 2: F = C * D =====
    # F[i][j] = sum_k C[i][k] * D[k][j]
    # ni' = nj (old), nj' = nl, nk' = nm
    # C is nj x nm, D is nm x nl, F is nj x nl
    movq    8(%rsp), %r15      # r15 = nj (rows of C)
    movq    24(%rsp), %rax     # rax = nl (cols of D/F)
    movq    32(%rsp), %rcx     # rcx = nm (k dim)

    # C=r12, D=r13, F=r10 (but r10 was clobbered, reload)
    movq    112(%rsp), %r10    # F

    xorl    %ebp, %ebp
.L2_i:
    cmpl    %r15, %ebp
    jge     .L2_done
    imull   %rax, %ebp, %r8
    leaq    (%r10, %r8, 8), %r10  # &F[i][0]
    xorl    %esi, %esi
.L2_zero:
    cmpl    %rax, %esi
    jge     .L2_zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r10, %rsi, 8)
    incq    %rsi
    jmp     .L2_zero
.L2_zd:
    xorl    %esi, %esi
.L2_k:
    cmpl    %rcx, %esi
    jge     .L2_ie
    # C[i][k] = r12 + i*nm + k
    imull   %rcx, %ebp, %r8
    leaq    (%r12, %r8, 8), %r8
    leaq    (%r8, %rsi, 8), %r8
    movsd   0(%r8), %xmm0
    xorl    %edx, %edx
.L2_j:
    cmpl    %rax, %edx
    jge     .L2_kn
    # D[k][j] = r13 + k*nl + j
    imull   %rax, %esi, %r8
    leaq    (%r13, %r8, 8), %r8
    leaq    (%r8, %rdx, 8), %r8
    movsd   0(%r8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   0(%r10, %rdx, 8), %xmm0
    movsd   %xmm0, 0(%r10, %rdx, 8)
    incq    %rdx
    jmp     .L2_jn
.L2_kn:
    incq    %rsi
    jmp     .L2_k
.L2_ie:
    incq    %ebp
    jmp     .L2_i
.L2_done:

    # ===== Phase 3: G = E * F =====
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # ni = 0(%rsp), nj = nl = 24(%rsp), nk = nj_old = 8(%rsp)
    movq    0(%rsp), %r15      # r15 = ni
    movq    24(%rsp), %rax     # rax = nl
    movq    8(%rsp), %rcx      # rcx = nj

    # E=r9, F=r10 (reload), G=r14
    movq    112(%rsp), %r10    # F
    # G is already in r14

    xorl    %ebp, %ebp
.L3_i:
    cmpl    %r15, %ebp
    jge     .L3_done
    imull   %rax, %ebp, %r8
    leaq    (%r14, %r8, 8), %r11  # &G[i][0] (using r11 as temp)
    xorl    %esi, %esi
.L3_zero:
    cmpl    %rax, %esi
    jge     .L3_zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r11, %rsi, 8)
    incq    %rsi
    jmp     .L3_zero
.L3_zd:
    xorl    %esi, %esi
.L3_k:
    cmpl    %rcx, %esi
    jge     .L3_ie
    # E[i][k] = r9 + i*nj + k
    imull   %rcx, %ebp, %r8
    leaq    (%r9, %r8, 8), %r8
    leaq    (%r8, %rsi, 8), %r8
    movsd   0(%r8), %xmm0
    xorl    %edx, %edx
.L3_j:
    cmpl    %rax, %edx
    jge     .L3_kn
    # F[k][j] = r10 + k*nl + j
    imull   %rax, %esi, %r8
    leaq    (%r10, %r8, 8), %r8
    leaq    (%r8, %rdx, 8), %r8
    movsd   0(%r8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   0(%r11, %rdx, 8), %xmm0
    movsd   %xmm0, 0(%r11, %rdx, 8)
    incq    %rdx
    jmp     .L3_jn
.L3_kn:
    incq    %rsi
    jmp     .L3_k
.L3_ie:
    incq    %ebp
    jmp     .L3_i
.L3_done:

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
.size mm3, .-mm3
