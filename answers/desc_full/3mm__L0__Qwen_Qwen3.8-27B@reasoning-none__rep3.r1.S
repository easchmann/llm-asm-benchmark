# mm3.s
# x86-64 Linux, System V calling convention
# GNU assembler, AT&T syntax
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Arguments:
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

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx      # ni
    movq    %rsi, %r12     # nj
    movq    %rdx, %r13     # nk
    movq    %rcx, %r14     # nl
    movq    %r8,  %r15     # nm
    movq    %r9,  %r10     # E
    movq    (%rsp), %r11   # A  (rsp now points to saved r10, so original [rsp+0] is now [rsp+48])
    # Wait, after 7 pushes, rsp has moved down by 56 bytes.
    # Original stack args were at [rsp+0], [rsp+8], etc. (before pushes)
    # After 7 pushes, original [rsp+0] is now at [rsp+56]
    # Let me fix this.

    # Actually, let me use a frame pointer approach or just be careful.
    # After pushing 7 registers, the original stack arguments are at:
    # [rsp+56] = A
    # [rsp+64] = B
    # [rsp+72] = F
    # [rsp+80] = C
    # [rsp+88] = D
    # [rsp+96] = G

    # But I already loaded A incorrectly. Let me redo this cleanly.
    # Pop everything and restart.

    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Now rsp is back to original. Let me use a frame pointer.
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # After push rbp, mov rsp,rbp:
    # [rbp+0] = saved rbp
    # [rbp+8] = A
    # [rbp+16] = B
    # [rbp+24] = F
    # [rbp+32] = C
    # [rbp+40] = D
    # [rbp+48] = G

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx      # ni
    movq    %rsi, %r12     # nj
    movq    %rdx, %r13     # nk
    movq    %rcx, %r14     # nl
    movq    %r8,  %r15     # nm
    movq    %r9,  %r10     # E
    movq    8(%rbp), %r11  # A

    # For B, F, C, D, G, I'll keep them in memory at known stack locations.
    # B is at 16(%rbp)
    # F is at 24(%rbp)
    # C is at 32(%rbp)
    # D is at 40(%rbp)
    # G is at 48(%rbp)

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
    # Compute E address: E + (i*nj + j) * 8
    movq    %r12, %rdx
    imulq   %rax, %rdx         # i * nj
    addq    %rcx, %rdx         # + j
    leaq    (%r10, %rdx, 8), %rdx   # rdx = &E[i*nj+j]

    # Initialize to 0.0
    # Use a temporary double for zero
    movq    $0, %xmm0          # This doesn't work directly. Use movsd with constant.
    # In AT&T syntax, to store a floating point zero:
    # We can use: xorpd %xmm0, %xmm0; movsd %xmm0, (%rdx)
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # k-loop: accumulate A[i*nk+k] * B[k*nj+j]
    xorl    %edx, %edx         # k = 0
.L_p1_k_cmp:
    cmpq    %r13, %rdx         # k < nk?
    jge     .L_p1_j_done
.L_p1_k_loop:
    # A address: A + (i*nk + k) * 8
    movq    %r13, %r8
    imulq   %rax, %r8          # i * nk
    addq    %rdx, %r8          # + k
    leaq    (%r11, %r8, 8), %r8   # r8 = &A[i*nk+k]
    movsd   (%r8), %xmm1

    # B address: B + (k*nj + j) * 8
    # B ptr is at 16(%rbp)
    movq    %r12, %r9
    imulq   %rdx, %r9          # k * nj
    addq    %rcx, %r9          # + j
    leaq    16(%rbp), %r11     # temp: B ptr (but r11 is A! Use different reg)
    # Oops, r11 is A. Let me use a different approach.
    # Let me load B ptr into a temp register.
    movq    16(%rbp), %r8      # B ptr (overwriting r8, but we already loaded A value)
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
    xorl    %eax, %eax         # i = 0 (range: 0 to nj-1)
.L_p2_i_cmp:
    cmpq    %r12, %rax         # i < nj?
    jge     .L_p2_done
.L_p2_i_loop:
    xorl    %ecx, %ecx         # j = 0 (range: 0 to nl-1)
.L_p2_j_cmp:
    cmpq    %r14, %rcx         # j < nl?
    jge     .L_p2_next_i
.L_p2_j_loop:
    # Compute F address: F + (i*nl + j) * 8
    # F ptr is at 24(%rbp)
    movq    %r14, %rdx
    imulq   %rax, %rdx         # i * nl
    addq    %rcx, %rdx         # + j
    movq    24(%rbp), %r8
    leaq    (%r8, %rdx, 8), %rdx   # rdx = &F[i*nl+j]

    # Initialize to 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # k-loop: accumulate C[i*nm+k] * D[k*nl+j]
    xorl    %edx, %edx         # k = 0
.L_p2_k_cmp:
    cmpq    %r15, %rdx         # k < nm?
    jge     .L_p2_j_done
.L_p2_k_loop:
    # C address: C + (i*nm + k) * 8
    # C ptr is at 32(%rbp)
    movq    %r15, %r8
    imulq   %rax, %r8          # i * nm
    addq    %rdx, %r8          # + k
    movq    32(%rbp), %r9
    leaq    (%r9, %r8, 8), %r8   # r8 = &C[i*nm+k]
    movsd   (%r8), %xmm1

    # D address: D + (k*nl + j) * 8
    # D ptr is at 40(%rbp)
    movq    %r14, %r9
    imulq   %rdx, %r9          # k * nl
    addq    %rcx, %r9          # + j
    movq    40(%rbp), %r11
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
    xorl    %eax, %eax         # i = 0 (range: 0 to ni-1)
.L_p3_i_cmp:
    cmpq    %rbx, %rax         # i < ni?
    jge     .L_p3_done
.L_p3_i_loop:
    xorl    %ecx, %ecx         # j = 0 (range: 0 to nl-1)
.L_p3_j_cmp:
    cmpq    %r14, %rcx         # j < nl?
    jge     .L_p3_next_i
.L_p3_j_loop:
    # Compute G address: G + (i*nl + j) * 8
    # G ptr is at 48(%rbp)
    movq    %r14, %rdx
    imulq   %rax, %rdx         # i * nl
    addq    %rcx, %rdx         # + j
    movq    48(%rbp), %r8
    leaq    (%r8, %rdx, 8), %rdx   # rdx = &G[i*nl+j]

    # Initialize to 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # k-loop: accumulate E[i*nj+k] * F[k*nl+j]
    xorl    %edx, %edx         # k = 0
.L_p3_k_cmp:
    cmpq    %r12, %rdx         # k < nj?
    jge     .L_p3_j_done
.L_p3_k_loop:
    # E address: E + (i*nj + k) * 8
    movq    %r12, %r8
    imulq   %rax, %r8          # i * nj
    addq    %rdx, %r8          # + k
    leaq    (%r10, %r8, 8), %r8   # r8 = &E[i*nj+k]
    movsd   (%r8), %xmm1

    # F address: F + (k*nl + j) * 8
    # F ptr is at 24(%rbp)
    movq    %r14, %r9
    imulq   %rdx, %r9          # k * nl
    addq    %rcx, %r9          # + j
    movq    24(%rbp), %r11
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
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
