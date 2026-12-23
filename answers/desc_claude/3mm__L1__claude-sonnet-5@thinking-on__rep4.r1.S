# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# E = A * B   (ni x nk) * (nk x nj) -> ni x nj
# F = C * D   (nj x nm) * (nm x nl) -> nj x nl
# G = E * F   (ni x nj) * (nj x nl) -> ni x nl
#
# All matrices row-major.

    .text
    .globl mm3
    .type mm3, @function

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp

    # Save scalar/pointer arguments to local stack slots.
    # NOTE: offsets -8(%rbp) .. -40(%rbp) are occupied by the pushed
    # callee-saved registers (rbx, r12, r13, r14, r15), so our locals
    # must start at -48(%rbp) or lower to avoid clobbering them.
    mov     %rdi, -48(%rbp)     # ni
    mov     %rsi, -56(%rbp)     # nj
    mov     %rdx, -64(%rbp)     # nk
    mov     %rcx, -72(%rbp)     # nl
    mov     %r8,  -80(%rbp)     # nm
    mov     %r9,  -88(%rbp)     # E

    mov     16(%rbp), %rax
    mov     %rax, -96(%rbp)     # A
    mov     24(%rbp), %rax
    mov     %rax, -104(%rbp)    # B
    mov     32(%rbp), %rax
    mov     %rax, -112(%rbp)    # F
    mov     40(%rbp), %rax
    mov     %rax, -120(%rbp)    # C
    mov     48(%rbp), %rax
    mov     %rax, -128(%rbp)    # D
    mov     56(%rbp), %rax
    mov     %rax, -136(%rbp)    # G

    # ---------------- Stage 1: E = A * B ----------------
    # rows=ni, cols=nj, inner=nk, Left=A, Right=B, Result=E
    mov     -48(%rbp), %r8      # rows (ni)
    mov     -56(%rbp), %r9      # cols (nj)
    mov     -64(%rbp), %r10     # inner (nk)
    mov     -96(%rbp), %r11     # A
    mov     -104(%rbp), %rbx    # B
    mov     -88(%rbp), %r12     # E

    xor     %r13, %r13
.L1_outer:
    cmp     %r8, %r13
    jge     .L1_done
    xor     %r14, %r14
.L1_mid:
    cmp     %r9, %r14
    jge     .L1_mid_done
    xorps   %xmm0, %xmm0
    xor     %r15, %r15
.L1_inner:
    cmp     %r10, %r15
    jge     .L1_inner_done
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r15, %rax
    movsd   (%r11,%rax,8), %xmm1
    mov     %r15, %rcx
    imul    %r9, %rcx
    add     %r14, %rcx
    movsd   (%rbx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r15
    jmp     .L1_inner
.L1_inner_done:
    mov     %r13, %rax
    imul    %r9, %rax
    add     %r14, %rax
    movsd   %xmm0, (%r12,%rax,8)
    inc     %r14
    jmp     .L1_mid
.L1_mid_done:
    inc     %r13
    jmp     .L1_outer
.L1_done:

    # ---------------- Stage 2: F = C * D ----------------
    # rows=nj, cols=nl, inner=nm, Left=C, Right=D, Result=F
    mov     -56(%rbp), %r8      # rows (nj)
    mov     -72(%rbp), %r9      # cols (nl)
    mov     -80(%rbp), %r10     # inner (nm)
    mov     -120(%rbp), %r11    # C
    mov     -128(%rbp), %rbx    # D
    mov     -112(%rbp), %r12    # F

    xor     %r13, %r13
.L2_outer:
    cmp     %r8, %r13
    jge     .L2_done
    xor     %r14, %r14
.L2_mid:
    cmp     %r9, %r14
    jge     .L2_mid_done
    xorps   %xmm0, %xmm0
    xor     %r15, %r15
.L2_inner:
    cmp     %r10, %r15
    jge     .L2_inner_done
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r15, %rax
    movsd   (%r11,%rax,8), %xmm1
    mov     %r15, %rcx
    imul    %r9, %rcx
    add     %r14, %rcx
    movsd   (%rbx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r15
    jmp     .L2_inner
.L2_inner_done:
    mov     %r13, %rax
    imul    %r9, %rax
    add     %r14, %rax
    movsd   %xmm0, (%r12,%rax,8)
    inc     %r14
    jmp     .L2_mid
.L2_mid_done:
    inc     %r13
    jmp     .L2_outer
.L2_done:

    # ---------------- Stage 3: G = E * F ----------------
    # rows=ni, cols=nl, inner=nj, Left=E, Right=F, Result=G
    mov     -48(%rbp), %r8      # rows (ni)
    mov     -72(%rbp), %r9      # cols (nl)
    mov     -56(%rbp), %r10     # inner (nj)
    mov     -88(%rbp), %r11     # E
    mov     -112(%rbp), %rbx    # F
    mov     -136(%rbp), %r12    # G

    xor     %r13, %r13
.L3_outer:
    cmp     %r8, %r13
    jge     .L3_done
    xor     %r14, %r14
.L3_mid:
    cmp     %r9, %r14
    jge     .L3_mid_done
    xorps   %xmm0, %xmm0
    xor     %r15, %r15
.L3_inner:
    cmp     %r10, %r15
    jge     .L3_inner_done
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r15, %rax
    movsd   (%r11,%rax,8), %xmm1
    mov     %r15, %rcx
    imul    %r9, %rcx
    add     %r14, %rcx
    movsd   (%rbx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r15
    jmp     .L3_inner
.L3_inner_done:
    mov     %r13, %rax
    imul    %r9, %rax
    add     %r14, %rax
    movsd   %xmm0, (%r12,%rax,8)
    inc     %r14
    jmp     .L3_mid
.L3_mid_done:
    inc     %r13
    jmp     .L3_outer
.L3_done:

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm3, .-mm3
