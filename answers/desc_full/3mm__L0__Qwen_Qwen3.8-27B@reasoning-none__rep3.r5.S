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

    # Set up frame pointer
    movq    %rsp, %rbp

    # Stack arguments (System V): after 7 pushes, rsp = rsp_entry - 56
    # rsp_entry = rbp + 56
    # A at [rsp_entry+0] = [rbp+56]
    # B at [rsp_entry+8] = [rbp+64]
    # F at [rsp_entry+16] = [rbp+72]
    # C at [rsp_entry+24] = [rbp+80]
    # D at [rsp_entry+32] = [rbp+88]
    # G at [rsp_entry+40] = [rbp+96]

    # Map arguments to registers
    movq    %rdi, %rbx      # ni
    movq    %rsi, %r12     # nj
    movq    %rdx, %r13     # nk
    movq    %rcx, %r14     # nl
    movq    %r8,  %r15     # nm
    movq    %r9,  %r10     # E
    movq    72(%rbp), %r11  # F

    # A at [rbp+56], B at [rbp+64], C at [rbp+80], D at [rbp+88], G at [rbp+96]
    # E = r10, F = r11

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
    movq    56(%rbp), %r9
    leaq    (%r9, %r8, 8), %r9   # r9 = &A[i*nk+k]
    movsd   (%r9), %xmm1

    # B[k*nj + j]
    movq    %r12, %r11
    imulq   %rdx, %r11         # k * nj
    addq    %rcx, %r11         # + j
    movq    64(%rbp), %r8
    leaq    (%r8, %r11, 8), %r8   # r8 = &B[k*nj+j]
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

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
    xorl    %eax, %eax         # i = 0 (to nj-1)
.L_p2_i_cmp:
    cmpq    %r12, %rax         # i < nj?
    jge     .L_p2_done
.L_p2_i_loop:
    xorl    %ecx, %ecx         # j = 0 (to nl-1)
.L_p2_j_cmp:
    cmpq    %r14, %rcx         # j < nl?
    jge     .L_p2_next_i
.L_p2_j_loop:
    # F[i*nl + j]
    movq    %r14, %rdx
    imulq   %rax, %rdx         # i * nl
    addq    %rcx, %rdx         # + j
    leaq    (%r11, %rdx, 8), %rdx   # rdx = &F[i*nl+j]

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
    movq    80(%rbp), %r9
    leaq    (%r9, %r8, 8), %r9   # r9 = &C[i*nm+k]
    movsd   (%r9), %xmm1

    # D[k*nl + j]
    movq    %r14, %r11
    imulq   %rdx, %r11         # k * nl
    addq    %rcx, %r11         # + j
    movq    88(%rbp), %r8
    leaq    (%r8, %r11, 8), %r8   # r8 = &D[k*nl+j]
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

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
    xorl    %eax, %eax         # i = 0 (to ni-1)
.L_p3_i_cmp:
    cmpq    %rbx, %rax         # i < ni?
    jge     .L_p3_done
.L_p3_i_loop:
    xorl    %ecx, %ecx         # j = 0 (to nl-1)
.L_p3_j_cmp:
    cmpq    %r14, %rcx         # j < nl?
    jge     .L_p3_next_i
.L_p3_j_loop:
    # G[i*nl + j]
    movq    %r14, %rdx
    imulq   %rax, %rdx         # i * nl
    addq    %rcx, %rdx         # + j
    movq    96(%rbp), %r8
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
    leaq    (%r11, %r9, 8), %r9   # r9 = &F[k*nl+j]
    movsd   (%r9), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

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
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %r11
    popq    %r10
    ret
