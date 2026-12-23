# mm3.S — G = (A*B)*(C*D)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX (256-bit). No external calls.
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Strategy:
#   Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
#   Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
#   Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
# Each output row is zeroed, then built up with an axpy-style kernel:
# for each k, row += A[i][k] * (row k of the right factor).

    .text
    .globl mm3
    .type  mm3, @function

# ------------------------------------------------------------------
# ZERO  count_reg
#   Zeroes *count_reg doubles at (%rdi).  Clobbers %rax, %rcx, %rdi.
# ------------------------------------------------------------------
.macro ZERO nreg
    movq    \nreg, %rcx
    movq    %rcx, %rax
    andq    $-4, %rcx
    andq    $3, %rax
    vpxor   %xmm3, %xmm3, %xmm3
    testq   %rcx, %rcx
    jz      .Lzt\@
.Lzv\@:
    vmovups %ymm3, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jnz     .Lzv\@
.Lzt\@:
    testq   %rax, %rax
    jz      .Lzd\@
.Lzs\@:
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rdi
    subq    $1, %rax
    jnz     .Lzs\@
.Lzd\@:
.endm

# ------------------------------------------------------------------
# AXPY  src_reg  count_reg
#   dest doubles at (%rdi) += ymm4-scalar-broadcast * src at (%src_reg),
#   for count_reg doubles.  Clobbers %rax, %rcx, %rsi, %rdi (rdi ends
#   one past the row), xmm0/ymm0.
# ------------------------------------------------------------------
.macro AXPY src, nreg
    movq    \nreg, %rcx
    movq    %rcx, %rax
    andq    $-4, %rcx
    andq    $3, %rax
    testq   %rcx, %rcx
    jz      .Lat\@
.Lav\@:
    vmovupd (\src), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovups %ymm0, (%rdi)
    addq    $32, \src
    addq    $32, %rdi
    subq    $4, %rcx
    jnz     .Lav\@
.Lat\@:
    testq   %rax, %rax
    jz      .Lad\@
.Las\@:
    vmovsd  (\src), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, \src
    addq    $8, %rdi
    subq    $1, %rax
    jnz     .Las\@
.Lad\@:
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    # Save register arguments.
    # r9 = E
    movq    %r9, 40(%rsp)
    # Register sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    movq    %rdi, 0(%rsp)           # ni
    movq    %rsi, 8(%rsp)           # nj
    movq    %rdx, 16(%rsp)          # nk
    movq    %rcx, 24(%rsp)          # nl
    movq    %r8, 32(%rsp)           # nm
    # Stack arguments (after 6 pushes + 56 bytes of locals):
    #   112(%rsp) = A   120(%rsp) = B   128(%rsp) = F
    #   136(%rsp) = C   144(%rsp) = D   152(%rsp) = G

# ==================================================================
# Phase 1: E = A * B    (E: ni x nj, A: ni x nk, B: nk x nj)
# ==================================================================
    movq    0(%rsp), %r12           # r12 = ni
    movq    8(%rsp), %rbx           # rbx = nj
    movq    16(%rsp), %rbp          # rbp = nk
    movq    112(%rsp), %r13         # r13 = A
    movq    120(%rsp), %r14         # r14 = B
    movq    40(%rsp), %r15          # r15 = E

    xorl    %r11d, %r11d            # i = 0
.Li1:
    cmpq    %r12, %r11
    jae     .Ldone1

    movq    %r11, %rax
    imulq   %rbx, %rax              # i * nj
    leaq    (%r15,%rax,8), %rdi     # Erow = E + i*nj
    ZERO    %rbx

    movq    %r11, %r8
    imulq   %rbp, %r8               # r8 = i * nk (A row offset)

    xorl    %r10d, %r10d            # k = 0
.Lk1:
    cmpq    %rbp, %r10
    jae     .Lendk1

    leaq    (%r13,%r8,8), %rsi      # Arow = A + i*nk
    vbroadcastsd (%rsi,%r10,8), %ymm4   # scalar = A[i][k]

    movq    %r10, %rax
    imulq   %rbx, %rax              # k * nj
    leaq    (%r14,%rax,8), %rsi     # B + k*nj (row k of B)

    movq    %r11, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %rdi     # Erow again

    AXPY    %rsi, %rbx

    incq    %r10
    jmp     .Lk1
.Lendk1:
    incq    %r11
    jmp     .Li1
.Ldone1:

# ==================================================================
# Phase 2: F = C * D    (F: nj x nl, C: nj x nm, D: nm x nl)
# ==================================================================
    movq    8(%rsp), %r12           # r12 = nj
    movq    24(%rsp), %rbx          # rbx = nl
    movq    32(%rsp), %rbp          # rbp = nm
    movq    136(%rsp), %r13         # r13 = C
    movq    144(%rsp), %r14         # r14 = D
    movq    128(%rsp), %r15         # r15 = F

    xorl    %r11d, %r11d            # i = 0
.Li2:
    cmpq    %r12, %r11
    jae     .Ldone2

    movq    %r11, %rax
    imulq   %rbx, %rax              # i * nl
    leaq    (%r15,%rax,8), %rdi     # Frow = F + i*nl
    ZERO    %rbx

    movq    %r11, %r8
    imulq   %rbp, %r8               # r8 = i * nm (C row offset)

    xorl    %r10d, %r10d            # k = 0
.Lk2:
    cmpq    %rbp, %r10
    jae     .Lendk2

    leaq    (%r13,%r8,8), %rsi      # Crow = C + i*nm
    vbroadcastsd (%rsi,%r10,8), %ymm4   # scalar = C[i][k]

    movq    %r10, %rax
    imulq   %rbx, %rax              # k * nl
    leaq    (%r14,%rax,8), %rsi     # D + k*nl (row k of D)

    movq    %r11, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %rdi     # Frow again

    AXPY    %rsi, %rbx

    incq    %r10
    jmp     .Lk2
.Lendk2:
    incq    %r11
    jmp     .Li2
.Ldone2:

# ==================================================================
# Phase 3: G = E * F    (G: ni x nl, E: ni x nj, F: nj x nl)
# ==================================================================
    movq    0(%rsp), %r12           # r12 = ni
    movq    24(%rsp), %rbx          # rbx = nl
    movq    8(%rsp), %rbp           # rbp = nj
    movq    40(%rsp), %r13          # r13 = E
    movq    128(%rsp), %r14         # r14 = F
    movq    152(%rsp), %r15         # r15 = G

    xorl    %r11d, %r11d            # i = 0
.Li3:
    cmpq    %r12, %r11
    jae     .Ldone3

    movq    %r11, %rax
    imulq   %rbx, %rax              # i * nl
    leaq    (%r15,%rax,8), %rdi     # Grow = G + i*nl
    ZERO    %rbx

    movq    %r11, %r8
    imulq   %rbp, %r8               # r8 = i * nj (E row offset)

    xorl    %r10d, %r10d            # j = 0
.Lk3:
    cmpq    %rbp, %r10
    jae     .Lendk3

    leaq    (%r13,%r8,8), %rsi      # Erow = E + i*nj
    vbroadcastsd (%rsi,%r10,8), %ymm4   # scalar = E[i][j]

    movq    %r10, %rax
    imulq   %rbx, %rax              # j * nl
    leaq    (%r14,%rax,8), %rsi     # F + j*nl (row j of F)

    movq    %r11, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %rdi     # Grow again

    AXPY    %rsi, %rbx

    incq    %r10
    jmp     .Lk3
.Lendk3:
    incq    %r11
    jmp     .Li3
.Ldone3:

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
