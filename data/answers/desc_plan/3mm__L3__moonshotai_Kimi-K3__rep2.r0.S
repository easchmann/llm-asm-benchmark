    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Generic row-major double multiply: Z (M x N) = X (M x K) * Y (K x N)
#   \mslot : memory operand holding M
#   \nslot : memory operand holding N
#   \kslot : memory operand holding K
#   \xslot : memory operand holding left-matrix pointer  X
#   \yslot : memory operand holding right-matrix pointer Y
#   \zslot : memory operand holding output-matrix pointer Z
#
# Register use inside:
#   rbx = rows remaining          rsi = K
#   rdi = N                       r8  = 8*(N & ~3)  (vector cutoff, bytes)
#   r9  = 8*K  (X row stride)     r10 = 8*N (Y/Z row stride, bytes)
#   r11 = current column byte offset
#   r12 = current X row           r13 = current Z row
#   r14 = Y base                  r15 = current Y element
#   rcx = k counter               rdx = current X element
# ---------------------------------------------------------------------------
    .macro  PASS mslot, nslot, kslot, xslot, yslot, zslot
    movq    \mslot, %rbx            # M rows to produce
    movq    \nslot, %rdi            # N
    movq    \kslot, %rsi            # K
    movq    \xslot, %r12            # X row pointer
    movq    \yslot, %r14            # Y base
    movq    \zslot, %r13            # Z row pointer
    leaq    (,%rsi,8), %r9          # X row stride = 8*K
    leaq    (,%rdi,8), %r10         # Y/Z row stride = 8*N
    movq    %rdi, %r8
    andq    $-4, %r8
    leaq    (,%r8,8), %r8           # vector cutoff = 8*(N & ~3)

1:                                  # ---- row loop ----
    xorl    %r11d, %r11d            # column byte offset = 8*j
2:                                  # ---- 4-wide vector blocks ----
    cmpq    %r8, %r11
    jae     4f
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    movq    %rsi, %rcx              # k counter
    movq    %r12, %rdx              # &X[i,0]
    leaq    (%r14,%r11), %r15       # &Y[0,j]
3:                                  # k loop (vector)
    vbroadcastsd (%rdx), %ymm1      # X[i,k] in all lanes
    vmovupd (%r15), %ymm2           # Y[k,j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rdx                # next X[i,k+1]
    addq    %r10, %r15              # next Y row
    decq    %rcx
    jne     3b
    vmovupd %ymm0, (%r13,%r11)      # Z[i,j..j+3]
    addq    $32, %r11
    jmp     2b
4:                                  # ---- scalar remainder ----
    cmpq    %r10, %r11
    jae     6f
    vxorpd  %xmm0, %xmm0, %xmm0     # accumulator = 0
    movq    %rsi, %rcx
    movq    %r12, %rdx
    leaq    (%r14,%r11), %r15
5:                                  # k loop (scalar)
    vmovsd  (%rdx), %xmm1           # X[i,k]
    vmovsd  (%r15), %xmm2           # Y[k,j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rdx
    addq    %r10, %r15
    decq    %rcx
    jne     5b
    vmovsd  %xmm0, (%r13,%r11)      # Z[i,j]
    addq    $8, %r11
    jmp     4b
6:                                  # ---- next row ----
    addq    %r9, %r12               # X row stride 8*K
    addq    %r10, %r13              # Z row stride 8*N
    decq    %rbx
    jne     1b
    .endm

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Entry:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#         stack: A, B, F, C, D, G
# ---------------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    # Save register arguments before the registers are reused.
    # Stack arguments are now at 16(%rbp)..56(%rbp): A, B, F, C, D, G.
    movq    %rdi, -48(%rbp)         # ni
    movq    %rsi, -56(%rbp)         # nj
    movq    %rdx, -64(%rbp)         # nk
    movq    %rcx, -72(%rbp)         # nl
    movq    %r8,  -80(%rbp)         # nm
    movq    %r9,  -88(%rbp)         # E

    # Pass 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    PASS    -48(%rbp), -56(%rbp), -64(%rbp), 16(%rbp), 24(%rbp), -88(%rbp)

    # Pass 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    PASS    -56(%rbp), -72(%rbp), -80(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)

    # Pass 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    PASS    -48(%rbp), -72(%rbp), -56(%rbp), -88(%rbp), 32(%rbp), 56(%rbp)

    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
