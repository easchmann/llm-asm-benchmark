    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV ABI:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack args at 16(%rbp): A, B, F, C, D, G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    movq    %r8,  -40(%rbp)     # nm
    movq    %r9,  -48(%rbp)     # E

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)     # A
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)     # B
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)     # F
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)     # C
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)     # D
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)     # G

    subq    $8, %rsp
    vxorpd  %ymm0, %ymm0, %ymm0

    # ===================== Phase 1: E = A*B =====================
    movq    -8(%rbp),  %r10     # ni
    movq    -16(%rbp), %r11     # nj
    movq    -24(%rbp), %r12     # nk

    # zero E (ni*nj doubles)
    movq    -48(%rbp), %rsi
    movq    %r10, %rax
    imulq   %r11, %rax
    testq   %rax, %rax
    jz      .Lzero1_done
.Lzero1:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lzero1
.Lzero1_done:

    xorq    %r13, %r13          # k = 0
.Lk1:
    cmpq    %r12, %r13
    jge     .Lk1_done

    xorq    %r14, %r14          # j = 0
.Lj1:
    cmpq    %r11, %r14
    jge     .Lj1_done

    # beta = B[k*nj + j]
    movq    -64(%rbp), %rsi
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    vmovsd  (%rsi,%rax,8), %xmm1

    # rdx = &A[0][k]  (stride nk doubles between rows)
    movq    -56(%rbp), %rdx
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rdx

    # rcx = &E[0][j]  (stride nj doubles between rows)
    movq    -48(%rbp), %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rcx

    movq    %r10, %r8           # i counter
    movq    %r12, %r9           # nk*8 stride
    shlq    $3, %r9
    movq    %r11, %rbx
    shlq    $3, %rbx            # nj*8 stride

    testq   %r8, %r8
    jz      .Lj1_next
.Li1_loop:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    %r9, %rdx
    addq    %rbx, %rcx
    decq    %r8
    jnz     .Li1_loop

.Lj1_next:
    incq    %r14
    jmp     .Lj1

.Lj1_done:
    incq    %r13
    jmp     .Lk1
.Lk1_done:

    # ===================== Phase 2: F = C*D =====================
    movq    -16(%rbp), %r10     # nj
    movq    -32(%rbp), %r11     # nl
    movq    -40(%rbp), %r12     # nm

    # zero F (nj*nl doubles)
    movq    -72(%rbp), %rsi
    movq    %r10, %rax
    imulq   %r11, %rax
    testq   %rax, %rax
    jz      .Lzero2_done
.Lzero2:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lzero2
.Lzero2_done:

    xorq    %r13, %r13          # m = 0
.Lm2:
    cmpq    %r12, %r13
    jge     .Lm2_done

    xorq    %r14, %r14          # l = 0
.Ll2:
    cmpq    %r11, %r14
    jge     .Ll2_done

    # delta = D[m*nl + l]
    movq    -88(%rbp), %rsi
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    vmovsd  (%rsi,%rax,8), %xmm1

    # rdx = &C[0][m]  (stride nm)
    movq    -80(%rbp), %rdx
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rdx

    # rcx = &F[0][l]  (stride nl)
    movq    -72(%rbp), %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rcx

    movq    %r10, %r8           # j counter
    movq    %r12, %r9
    shlq    $3, %r9             # nm*8
    movq    %r11, %rbx
    shlq    $3, %rbx            # nl*8

    testq   %r8, %r8
    jz      .Ll2_next
.Lj2_loop:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    %r9, %rdx
    addq    %rbx, %rcx
    decq    %r8
    jnz     .Lj2_loop

.Ll2_next:
    incq    %r14
    jmp     .Ll2

.Ll2_done:
    incq    %r13
    jmp     .Lm2
.Lm2_done:

    # ===================== Phase 3: G = E*F =====================
    movq    -8(%rbp),  %r10     # ni
    movq    -16(%rbp), %r12     # nj
    movq    -32(%rbp), %r11     # nl

    # zero G (ni*nl doubles)
    movq    -96(%rbp), %rsi
    movq    %r10, %rax
    imulq   %r11, %rax
    testq   %rax, %rax
    jz      .Lzero3_done
.Lzero3:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lzero3
.Lzero3_done:

    xorq    %r13, %r13          # j = 0
.Lj3:
    cmpq    %r12, %r13
    jge     .Lj3_done

    xorq    %r14, %r14          # l = 0
.Ll3:
    cmpq    %r11, %r14
    jge     .Ll3_done

    # delta = F[j*nl + l]
    movq    -72(%rbp), %rsi
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    vmovsd  (%rsi,%rax,8), %xmm1

    # rdx = &E[0][j]  (stride nj)
    movq    -48(%rbp), %rdx
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rdx

    # rcx = &G[0][l]  (stride nl)
    movq    -96(%rbp), %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rcx

    movq    %r10, %r8           # i counter
    movq    %r12, %r9
    shlq    $3, %r9             # nj*8
    movq    %r11, %rbx
    shlq    $3, %rbx            # nl*8

    testq   %r8, %r8
    jz      .Ll3_next
.Li3_loop:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    %r9, %rdx
    addq    %rbx, %rcx
    decq    %r8
    jnz     .Li3_loop

.Ll3_next:
    incq    %r14
    jmp     .Ll3

.Ll3_done:
    incq    %r13
    jmp     .Lj3
.Lj3_done:

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack, "", @progbits
