# mm3.s
# x86-64 Linux, System V calling convention
# GNU assembler, AT&T syntax
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Arguments (System V):
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E
#   [rsp+0]  = A
#   [rsp+8]  = B
#   [rsp+16] = F
#   [rsp+24] = C
#   [rsp+32] = D
#   [rsp+40] = G

    .globl mm3
    .text
    .p2align 4

mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # After 8 pushes, rsp has moved down by 64 bytes.
    # Original stack args were at [rsp+0] etc. before pushes.
    # Now they are at [rsp+64], [rsp+72], etc.
    #
    # Let's load them:
    movq    64(%rsp), %r11   # A
    movq    72(%rsp), %r10   # B
    movq    80(%rsp), %r9    # F
    movq    88(%rsp), %r15   # C
    movq    96(%rsp), %r13   # D  -- wait, r13 is nk. Let me reorganize.

    # Let me restart more carefully.
    # Pop everything first.
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Use a frame pointer for clarity.
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $0, %rsp  # no extra space needed if we're careful

    # Now arguments from registers:
    # ni = %rdi, nj = %rsi, nk = %rdx, nl = %rcx, nm = %r8, E = %r9
    # Stack args (relative to rbp):
    # [rbp+8]  = A
    # [rbp+16] = B
    # [rbp+24] = F
    # [rbp+32] = C
    # [rbp+40] = D
    # [rbp+48] = G

    # Map to callee-saved registers:
    movq    %rdi, %rbx      # ni
    movq    %rsi, %r12     # nj
    movq    %rdx, %r13     # nk
    movq    %rcx, %r14     # nl
    movq    %r8,  %r15     # nm
    movq    %r9,  %r10     # E
    movq    8(%rbp), %r11  # A
    # B at 16(%rbp), F at 24(%rbp), C at 32(%rbp), D at 40(%rbp), G at 48(%rbp)
    # We'll load B, F, C, D, G into registers as needed.

    # =========================================================================
    # Phase 1: E = A * B
    # E[i*nj + j] = sum_{k=0}^{nk-1} A[i*nk + k] * B[k*nj + j]
    # =========================================================================
    xorl    %eax, %eax         # i = 0
.L_p1_i_cmp:
    cmpq    %rbx, %rax         # i < ni?
    jge     .L_p1_done
.L_p1_i_loop:
    xorl    %ecx, %ecx         # j = 0
.L_p1_j_cmp:
    cmpq    %r12, %rcx         # j < nj?
    jge     .L_p1_next_i
.L_p1_j_loop:
    # Compute E address: &E[i*nj + j]
    movq    %r12, %rdx
    imulq   %rax, %rdx         # i * nj
    addq    %rcx, %rdx         # + j
    leaq    (%r10, %rdx, 8), %rdx   # rdx = &E[i*nj+j]

    # Initialize to 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # k-loop
    xorl    %edx, %edx         # k = 0
.L_p1_k_cmp:
    cmpq    %r13, %rdx         # k < nk?
    jge     .L_p1_j_done
.L_p1_k_loop:
    # A[i*nk + k]
    movq    %r13, %r8
    imulq   %rax, %r8          # i * nk
    addq    %rdx, %r8          # + k
    leaq    (%r11, %r8, 8), %r8   # r8 = &A[i*nk+k]
    movsd   (%r8), %xmm1

    # B[k*nj + j]
    movq    %r12, %r9
    imulq   %rdx, %r9          # k * nj
    addq    %rcx, %r9          # + j
    movq    16(%rbp), %r8      # B ptr
    leaq    (%r8, %r9, 8), %r8   # r8 = &B[k*nj+j]
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, (%rdx)

    incq    %rdx
    jmp     .L_p1_k_cmp
.L_p1_j_done:
    incq    %rcx
    jmp     .L_p1_j_cmp
.L_p1_next_i:
    incq    %rax
    jmp     .L_p1_i_cmp
.L_p1_done:

    # =========================================================================
    # Phase 2: F = C * D
    # F[i*nl + j] = sum_{k=0}^{nm-1} C[i*nm + k] * D[k*nl + j]
    # =========================================================================
    xorl    %eax, %eax         # i = 0 (0 to nj-1)
.L_p2_i_cmp:
    cmpq    %r12, %rax         # i < nj?
    jge     .L_p2_done
.L_p2_i_loop:
    xorl    %ecx, %ecx         # j = 0 (0 to nl-1)
.L_p2_j_cmp:
    cmpq    %r14, %rcx         # j < nl?
    jge     .L_p2_next_i
.L_p2_j_loop:
    # F[i*nl + j]
    movq    %r14, %rdx
    imulq   %rax, %rdx         # i * nl
    addq    %rcx, %rdx         # + j
    movq    24(%rbp), %r8      # F ptr
    leaq    (%r8, %rdx, 8), %rdx   # rdx = &F[i*nl+j]

    # Initialize to 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # k-loop
    xorl    %edx, %edx         # k = 0
.L_p2_k_cmp:
    cmpq    %r15, %rdx         # k < nm?
    jge     .L_p2_j_done
.L_p2_k_loop:
    # C[i*nm + k]
    movq    %r15, %r8
    imulq   %rax, %r8          # i * nm
    addq    %rdx, %r8          # + k
    movq    32(%rbp), %r9      # C ptr
    leaq    (%r9, %r8, 8), %r8   # r8 = &C[i*nm+k]
    movsd   (%r8), %xmm1

    # D[k*nl + j]
    movq    %r14, %r9
    imulq   %rdx, %r9          # k * nl
    addq    %rcx, %r9          # + j
    movq    40(%rbp), %r11     # D ptr
    leaq    (%r11, %r9, 8), %r11  # r11 = &D[k*nl+j]
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, (%rdx)

    incq    %rdx
    jmp     .L_p2_k_cmp
.L_p2_j_done:
    incq    %rcx
    jmp     .L_p2_j_cmp
.L_p2_next_i:
    incq    %rax
    jmp     .L_p2_i_cmp
.L_p2_done:

    # =========================================================================
    # Phase 3: G = E * F
    # G[i*nl + j] = sum_{k=0}^{nj-1} E[i*nj + k] * F[k*nl + j]
    # =========================================================================
    xorl    %eax, %eax         # i = 0 (0 to ni-1)
.L_p3_i_cmp:
    cmpq    %rbx, %rax         # i < ni?
    jge     .L_p3_done
.L_p3_i_loop:
    xorl    %ecx, %ecx         # j = 0 (0 to nl-1)
.L_p3_j_cmp:
    cmpq    %r14, %rcx         # j < nl?
    jge     .L_p3_next_i
.L_p3_j_loop:
    # G[i*nl + j]
    movq    %r14, %rdx
    imulq   %rax, %rdx         # i * nl
    addq    %rcx, %rdx         # + j
    movq    48(%rbp), %r8      # G ptr
    leaq    (%r8, %rdx, 8), %rdx   # rdx = &G[i*nl+j]

    # Initialize to 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # k-loop
    xorl    %edx, %edx         # k = 0
.L_p3_k_cmp:
    cmpq    %r12, %rdx         # k < nj?
    jge     .L_p3_j_done
.L_p3_k_loop:
    # E[i*nj + k]
    movq    %r12, %r8
    imulq   %rax, %r8          # i * nj
    addq    %rdx, %r8          # + k
    leaq    (%r10, %r8, 8), %r8   # r8 = &E[i*nj+k]
    movsd   (%r8), %xmm1

    # F[k*nl + j]
    movq    %r14, %r9
    imulq   %rdx, %r9          # k * nl
    addq    %rcx, %r9          # + j
    movq    24(%rbp), %r11     # F ptr
    leaq    (%r11, %r9, 8), %r11  # r11 = &F[k*nl+j]
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, (%rdx)

    incq    %rdx
    jmp     .L_p3_k_cmp
.L_p3_j_done:
    incq    %rcx
    jmp     .L_p3_j_cmp
.L_p3_next_i:
    incq    %rax
    jmp     .L_p3_i_cmp
.L_p3_done:

    # Epilogue
    popq    %rbp
    ret
