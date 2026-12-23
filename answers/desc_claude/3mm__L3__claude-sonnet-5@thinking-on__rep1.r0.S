# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G);
#
# Computes E = A*B (ni x nk)*(nk x nj) = ni x nj
#          F = C*D (nj x nm)*(nm x nl) = nj x nl
#          G = E*F (ni x nj)*(nj x nl) = ni x nl
#
# SysV AMD64 argument layout on entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack: [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G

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
    sub     $48, %rsp

    # After "push %rbp; mov %rsp,%rbp" the stack arguments sit at fixed
    # offsets from %rbp regardless of later pushes/subs:
    #   A = 16(%rbp)  B = 24(%rbp)  F = 32(%rbp)
    #   C = 40(%rbp)  D = 48(%rbp)  G = 56(%rbp)

    # Save register-passed scalar args and E into local slots
    # (placed below the 5 saved callee-saved registers, i.e. below -40(%rbp))
    movq    %rdi, -48(%rbp)   # ni
    movq    %rsi, -56(%rbp)   # nj
    movq    %rdx, -64(%rbp)   # nk
    movq    %rcx, -72(%rbp)   # nl
    movq    %r8,  -80(%rbp)   # nm
    movq    %r9,  -88(%rbp)   # E

    # ---------------------------------------------------------------
    # Block 1: E = A * B   (p = ni, q = nk, r = nj)
    #   dst=E  src1=A  src2=B
    # ---------------------------------------------------------------
    movq    -48(%rbp), %rax      # p = ni
    movq    16(%rbp), %rbx       # src1 = A
    movq    24(%rbp), %rcx       # src2 = B
    movq    -88(%rbp), %r15      # dst = E
    xorq    %r12, %r12           # i = 0
.L1_outer:
    cmpq    %rax, %r12
    jge     .L1_end

    movq    %r12, %r10
    imulq   -64(%rbp), %r10      # i*q (q=nk)
    leaq    (%rbx,%r10,8), %r10  # row_i of src1 (A)

    movq    %r12, %r11
    imulq   -56(%rbp), %r11      # i*r (r=nj)
    leaq    (%r15,%r11,8), %r11  # row_i of dst (E)

    xorq    %r13, %r13           # j = 0
.L1_mid:
    cmpq    -56(%rbp), %r13      # r = nj
    jge     .L1_next_i

    movq    %r10, %r8            # s1ptr
    leaq    (%rcx,%r13,8), %r9   # s2ptr = src2 + j*8
    pxor    %xmm0, %xmm0
    xorq    %r14, %r14           # k = 0
.L1_inner:
    cmpq    -64(%rbp), %r14      # q = nk
    jge     .L1_store
    movsd   (%r8), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    movq    -56(%rbp), %rdx      # r = nj (row stride of src2)
    leaq    (%r9,%rdx,8), %r9
    incq    %r14
    jmp     .L1_inner
.L1_store:
    movsd   %xmm0, (%r11,%r13,8)
    incq    %r13
    jmp     .L1_mid
.L1_next_i:
    incq    %r12
    jmp     .L1_outer
.L1_end:

    # ---------------------------------------------------------------
    # Block 2: F = C * D   (p = nj, q = nm, r = nl)
    #   dst=F  src1=C  src2=D
    # ---------------------------------------------------------------
    movq    -56(%rbp), %rax      # p = nj
    movq    40(%rbp), %rbx       # src1 = C
    movq    48(%rbp), %rcx       # src2 = D
    movq    32(%rbp), %r15       # dst = F
    xorq    %r12, %r12
.L2_outer:
    cmpq    %rax, %r12
    jge     .L2_end

    movq    %r12, %r10
    imulq   -80(%rbp), %r10      # i*q (q=nm)
    leaq    (%rbx,%r10,8), %r10

    movq    %r12, %r11
    imulq   -72(%rbp), %r11      # i*r (r=nl)
    leaq    (%r15,%r11,8), %r11

    xorq    %r13, %r13
.L2_mid:
    cmpq    -72(%rbp), %r13      # r = nl
    jge     .L2_next_i

    movq    %r10, %r8
    leaq    (%rcx,%r13,8), %r9
    pxor    %xmm0, %xmm0
    xorq    %r14, %r14
.L2_inner:
    cmpq    -80(%rbp), %r14      # q = nm
    jge     .L2_store
    movsd   (%r8), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    movq    -72(%rbp), %rdx      # r = nl
    leaq    (%r9,%rdx,8), %r9
    incq    %r14
    jmp     .L2_inner
.L2_store:
    movsd   %xmm0, (%r11,%r13,8)
    incq    %r13
    jmp     .L2_mid
.L2_next_i:
    incq    %r12
    jmp     .L2_outer
.L2_end:

    # ---------------------------------------------------------------
    # Block 3: G = E * F   (p = ni, q = nj, r = nl)
    #   dst=G  src1=E  src2=F
    # ---------------------------------------------------------------
    movq    -48(%rbp), %rax      # p = ni
    movq    -88(%rbp), %rbx      # src1 = E
    movq    32(%rbp), %rcx       # src2 = F
    movq    56(%rbp), %r15       # dst = G
    xorq    %r12, %r12
.L3_outer:
    cmpq    %rax, %r12
    jge     .L3_end

    movq    %r12, %r10
    imulq   -56(%rbp), %r10      # i*q (q=nj)
    leaq    (%rbx,%r10,8), %r10

    movq    %r12, %r11
    imulq   -72(%rbp), %r11      # i*r (r=nl)
    leaq    (%r15,%r11,8), %r11

    xorq    %r13, %r13
.L3_mid:
    cmpq    -72(%rbp), %r13      # r = nl
    jge     .L3_next_i

    movq    %r10, %r8
    leaq    (%rcx,%r13,8), %r9
    pxor    %xmm0, %xmm0
    xorq    %r14, %r14
.L3_inner:
    cmpq    -56(%rbp), %r14      # q = nj
    jge     .L3_store
    movsd   (%r8), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    movq    -72(%rbp), %rdx      # r = nl
    leaq    (%r9,%rdx,8), %r9
    incq    %r14
    jmp     .L3_inner
.L3_store:
    movsd   %xmm0, (%r11,%r13,8)
    incq    %r13
    jmp     .L3_mid
.L3_next_i:
    incq    %r12
    jmp     .L3_outer
.L3_end:

    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
