    .text
    .globl mm3
    .type mm3,@function
mm3:
    # void mm3(long ni, long nj, long nk, long nl, long nm,
    #          double *E, const double *A, const double *B,
    #          double *F, const double *C, const double *D, double *G)
    #
    # Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args (relative to entry rsp, before any push):
    #   [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # After 6 pushes (48 bytes), stack args now at:
    #   A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp)

    movq %rdi, %r12      # ni   (persistent)
    movq %rsi, %r13      # nj   (persistent)
    movq %rcx, %r15      # nl   (persistent)
    movq %r9,  %rbp      # E pointer (persistent)
    # rdx already holds nk, r8 already holds nm (left in place)

    # =======================================================
    # Block 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
    #   rows = ni (r12), inner = nk (rdx), cols = nj (r13)
    # =======================================================
    movq 56(%rsp), %rdi   # A_row = A base
    movq 64(%rsp), %rsi   # B_base
    movq %rbp, %rax       # E_row = E base

    xor %r14, %r14
.L1_i:
    cmp %r12, %r14
    jge .L1_i_done

    pxor %xmm0, %xmm0
    xor %r9, %r9
.L1_z:
    cmp %r13, %r9
    jge .L1_z_done
    movsd %xmm0, (%rax,%r9,8)
    inc %r9
    jmp .L1_z
.L1_z_done:

    movq %rsi, %r10        # B_row = B_base
    xor %rbx, %rbx         # k_cnt = 0
.L1_k:
    cmp %rdx, %rbx
    jge .L1_k_done

    movsd (%rdi,%rbx,8), %xmm1    # a = A[i][k]

    xor %r9, %r9
.L1_j:
    cmp %r13, %r9
    jge .L1_j_done
    movsd (%r10,%r9,8), %xmm2     # B[k][j]
    mulsd %xmm1, %xmm2
    movsd (%rax,%r9,8), %xmm3     # E[i][j]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax,%r9,8)
    inc %r9
    jmp .L1_j
.L1_j_done:

    leaq (%r10,%r13,8), %r10      # B_row += nj*8
    inc %rbx
    jmp .L1_k
.L1_k_done:

    leaq (%rax,%r13,8), %rax      # E_row += nj*8
    leaq (%rdi,%rdx,8), %rdi      # A_row += nk*8
    inc %r14
    jmp .L1_i
.L1_i_done:

    # =======================================================
    # Block 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
    #   rows = nj (r13), inner = nm (r8), cols = nl (r15)
    # =======================================================
    movq 80(%rsp), %rdi   # C_row = C base
    movq 88(%rsp), %rsi   # D_base
    movq 72(%rsp), %rax   # F_row = F base

    xor %r14, %r14
.L2_i:
    cmp %r13, %r14
    jge .L2_i_done

    pxor %xmm0, %xmm0
    xor %r9, %r9
.L2_z:
    cmp %r15, %r9
    jge .L2_z_done
    movsd %xmm0, (%rax,%r9,8)
    inc %r9
    jmp .L2_z
.L2_z_done:

    movq %rsi, %r10
    xor %rbx, %rbx
.L2_k:
    cmp %r8, %rbx
    jge .L2_k_done

    movsd (%rdi,%rbx,8), %xmm1    # a = C[i][k]

    xor %r9, %r9
.L2_j:
    cmp %r15, %r9
    jge .L2_j_done
    movsd (%r10,%r9,8), %xmm2     # D[k][j]
    mulsd %xmm1, %xmm2
    movsd (%rax,%r9,8), %xmm3     # F[i][j]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax,%r9,8)
    inc %r9
    jmp .L2_j
.L2_j_done:

    leaq (%r10,%r15,8), %r10
    inc %rbx
    jmp .L2_k
.L2_k_done:

    leaq (%rax,%r15,8), %rax
    leaq (%rdi,%r8,8), %rdi
    inc %r14
    jmp .L2_i
.L2_i_done:

    # =======================================================
    # Block 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
    #   rows = ni (r12), inner = nj (r13), cols = nl (r15)
    # =======================================================
    movq %rbp, %rdi        # E_row = E base
    movq 72(%rsp), %rsi    # F_base
    movq 96(%rsp), %rax    # G_row = G base

    xor %r14, %r14
.L3_i:
    cmp %r12, %r14
    jge .L3_i_done

    pxor %xmm0, %xmm0
    xor %r9, %r9
.L3_z:
    cmp %r15, %r9
    jge .L3_z_done
    movsd %xmm0, (%rax,%r9,8)
    inc %r9
    jmp .L3_z
.L3_z_done:

    movq %rsi, %r10
    xor %rbx, %rbx
.L3_k:
    cmp %r13, %rbx
    jge .L3_k_done

    movsd (%rdi,%rbx,8), %xmm1    # a = E[i][k]

    xor %r9, %r9
.L3_j:
    cmp %r15, %r9
    jge .L3_j_done
    movsd (%r10,%r9,8), %xmm2     # F[k][j]
    mulsd %xmm1, %xmm2
    movsd (%rax,%r9,8), %xmm3     # G[i][j]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax,%r9,8)
    inc %r9
    jmp .L3_j
.L3_j_done:

    leaq (%r10,%r15,8), %r10
    inc %rbx
    jmp .L3_k
.L3_k_done:

    leaq (%rax,%r15,8), %rax
    leaq (%rdi,%r13,8), %rdi
    inc %r14
    jmp .L3_i
.L3_i_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3
