# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# G = (A*B) * (C*D)
# E used as scratch for A*B (ni x nj)
# F used as scratch for C*D (nj x nl)

    .text
    .globl mm3
    .type mm3,@function

mm3:
    push    %rbp
    # Save incoming register args onto the stack immediately, together with
    # the stack-passed args, into one contiguous frame we fully control.
    # Frame slots (8 bytes each), accessed as off(%rbp) after we set rbp:
    #   ni, nj, nk, nl, nm, E, A, B, F, C, D, G   = 12 slots = 96 bytes
    sub     $96, %rsp
    mov     %rsp, %rbp
    # At function entry (before the "push %rbp"), the stack-passed args were at:
    #   8(original_rsp)=A, 16=B, 24=F, 32=C, 40=D, 48=G
    # We pushed rbp (8 bytes) then sub 96 => current rsp = original_rsp - 8 - 96
    # So original stack args, relative to current %rsp (=%rbp), are at:
    #   A: 8 + 8 + 96 = 112(%rbp)
    #   B: 120(%rbp)
    #   F: 128(%rbp)
    #   C: 136(%rbp)
    #   D: 144(%rbp)
    #   G: 152(%rbp)
    movq    %rdi, 0(%rbp)      # ni
    movq    %rsi, 8(%rbp)      # nj
    movq    %rdx, 16(%rbp)     # nk
    movq    %rcx, 24(%rbp)     # nl
    movq    %r8,  32(%rbp)     # nm
    movq    %r9,  40(%rbp)     # E
    movq    112(%rbp), %rax
    movq    %rax, 48(%rbp)     # A
    movq    120(%rbp), %rax
    movq    %rax, 56(%rbp)     # B
    movq    128(%rbp), %rax
    movq    %rax, 64(%rbp)     # F
    movq    136(%rbp), %rax
    movq    %rax, 72(%rbp)     # C
    movq    144(%rbp), %rax
    movq    %rax, 80(%rbp)     # D
    movq    152(%rbp), %rax
    movq    %rax, 88(%rbp)     # G

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # rbp still points to our frame base; pushes after rbp don't affect rbp-relative offsets.

    # ===================== Phase 1: E = A * B =====================
    # E: ni x nj,  A: ni x nk,  B: nk x nj
    movq    0(%rbp), %r12       # ni
    movq    8(%rbp), %r13       # nj
    movq    16(%rbp), %r14      # nk
    movq    48(%rbp), %rax      # A
    movq    56(%rbp), %rbx      # B
    movq    40(%rbp), %rcx      # E

    xorq    %r8, %r8            # i = 0
.p1_i:
    cmpq    %r12, %r8
    jge     .p1_done
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%rcx,%r9,8), %r10  # Erow = &E[i*nj]

    xorq    %r11, %r11
    xorps   %xmm0, %xmm0
.p1_zero:
    cmpq    %r13, %r11
    jge     .p1_zero_done
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .p1_zero
.p1_zero_done:

    movq    %r8, %r9
    imulq   %r14, %r9
    leaq    (%rax,%r9,8), %r15  # Arow = &A[i*nk]

    xorq    %r9, %r9            # k = 0
.p1_k:
    cmpq    %r14, %r9
    jge     .p1_i_next
    movsd   (%r15,%r9,8), %xmm1
    movddup %xmm1, %xmm1

    movq    %r9, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # Brow = &B[k*nj]

    xorq    %rsi, %rsi           # j = 0
.p1_j:
    cmpq    %r13, %rsi
    jge     .p1_k_next
    movsd   (%r10,%rsi,8), %xmm2
    movsd   (%rdx,%rsi,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .p1_j
.p1_k_next:
    incq    %r9
    jmp     .p1_k
.p1_i_next:
    incq    %r8
    jmp     .p1_i
.p1_done:

    # ===================== Phase 2: F = C * D =====================
    # F: nj x nl,  C: nj x nm,  D: nm x nl
    movq    8(%rbp), %r12       # nj
    movq    24(%rbp), %r13      # nl
    movq    32(%rbp), %r14      # nm
    movq    72(%rbp), %rax      # C
    movq    80(%rbp), %rbx      # D
    movq    64(%rbp), %rcx      # F

    xorq    %r8, %r8            # i = 0 (row index into C/F, 0..nj-1)
.p2_i:
    cmpq    %r12, %r8
    jge     .p2_done
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%rcx,%r9,8), %r10  # Frow = &F[i*nl]

    xorq    %r11, %r11
    xorps   %xmm0, %xmm0
.p2_zero:
    cmpq    %r13, %r11
    jge     .p2_zero_done
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .p2_zero
.p2_zero_done:

    movq    %r8, %r9
    imulq   %r14, %r9
    leaq    (%rax,%r9,8), %r15  # Crow = &C[i*nm]

    xorq    %r9, %r9            # k = 0 (0..nm-1)
.p2_k:
    cmpq    %r14, %r9
    jge     .p2_i_next
    movsd   (%r15,%r9,8), %xmm1
    movddup %xmm1, %xmm1

    movq    %r9, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # Drow = &D[k*nl]

    xorq    %rsi, %rsi
.p2_j:
    cmpq    %r13, %rsi
    jge     .p2_k_next
    movsd   (%r10,%rsi,8), %xmm2
    movsd   (%rdx,%rsi,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .p2_j
.p2_k_next:
    incq    %r9
    jmp     .p2_k
.p2_i_next:
    incq    %r8
    jmp     .p2_i
.p2_done:

    # ===================== Phase 3: G = E * F =====================
    # G: ni x nl,  E: ni x nj,  F: nj x nl
    movq    0(%rbp), %r12       # ni
    movq    24(%rbp), %r13      # nl
    movq    8(%rbp), %r14       # nj
    movq    40(%rbp), %rax      # E
    movq    64(%rbp), %rbx      # F
    movq    88(%rbp), %rcx      # G

    xorq    %r8, %r8            # i = 0
.p3_i:
    cmpq    %r12, %r8
    jge     .p3_done
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%rcx,%r9,8), %r10  # Grow = &G[i*nl]

    xorq    %r11, %r11
    xorps   %xmm0, %xmm0
.p3_zero:
    cmpq    %r13, %r11
    jge     .p3_zero_done
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .p3_zero
.p3_zero_done:

    movq    %r8, %r9
    imulq   %r14, %r9
    leaq    (%rax,%r9,8), %r15  # Erow = &E[i*nj]

    xorq    %r9, %r9            # k = 0 (0..nj-1)
.p3_k:
    cmpq    %r14, %r9
    jge     .p3_i_next
    movsd   (%r15,%r9,8), %xmm1
    movddup %xmm1, %xmm1

    movq    %r9, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # Frow = &F[k*nl]

    xorq    %rsi, %rsi
.p3_j:
    cmpq    %r13, %rsi
    jge     .p3_k_next
    movsd   (%r10,%rsi,8), %xmm2
    movsd   (%rdx,%rsi,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .p3_j
.p3_k_next:
    incq    %r9
    jmp     .p3_k
.p3_i_next:
    incq    %r8
    jmp     .p3_i
.p3_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $96, %rsp
    pop     %rbp
    ret

    .size mm3, .-mm3
