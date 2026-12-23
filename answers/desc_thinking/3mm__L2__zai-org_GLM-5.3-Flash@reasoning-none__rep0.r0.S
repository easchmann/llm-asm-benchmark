/* call-id: 812513 */

# ---------------------------------------------------------------------------
# mm3 -- G = (A*B)*(C*D)
#
#   ni, nj, nk, nl, nm : runtime dimensions (all >= 1)
#   A : ni x nk        B : nk x nj        E := A*B   (ni x nj, scratch)
#   C : nj x nm        D : nm x nl        F := C*D   (nj x nl, scratch)
#   G : ni x nl        (output only)
#
# All matrices row-major, double precision:
#   element (i,j) of a matrix with c columns lives at index i*c + j.
#
# GNU assembler, AT&T syntax, System V x86-64 calling convention.
# Uses AVX (VEX-encoded, 256-bit).  No AVX-512, no function calls.
# ---------------------------------------------------------------------------

    .text

# ---------------------------------------------------------------------------
# MATMUL macro:  C = A * B
#
#   register inputs:   %rdi = C  (m x n, written only -- never read)
#                      %rsi = A  (m x k)
#                      %rdx = B  (k x n)
#                      %rcx = m, %r8 = n, %r9 = k
#
#   For every row i of C the product row is accumulated in SIMD registers.
#   The row is processed in blocks of 16 doubles (4 ymm accumulators),
#   then blocks of 8, then blocks of 4, then a scalar tail, so every
#   store stays inside the row.  Accumulation order for each output
#   element is kk = 0..k-1, identical to the naive triple loop.
# ---------------------------------------------------------------------------

    .macro MATMUL
    movq    %rsi, %r10              # r10 = current A row
    movq    %rdi, %r11              # r11 = current C row
    movq    %rdx, %r14              # r14 = B base
    movq    %rcx, %r12              # r12 = rows remaining
    movq    %r8,  %r13              # r13 = n
    movq    %r8,  %r15
    shlq    $3,   %r15              # r15 = n*8  (B and C row stride)
    movq    %r9,  %r8
    shlq    $3,   %r8               # r8  = k*8  (A row stride)

    testq   %r12, %r12
    jz      .Lmdone\@
.Lmrow\@:
    movq    %r13, %rcx              # columns left in this row
    xorl    %esi, %esi              # byte offset of current column

.Lc16\@:
    cmpq    $16, %rcx
    jb      .Lc8\@
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r10, %rdx              # rdx walks A[i][kk]
    movq    %r14, %rax              # rax walks B rows
    testq   %r9,  %r9
    jz      .Ls16\@
    movq    %r9,  %rdi
.Lk16\@:
    vbroadcastsd (%rdx), %ymm8
    vmulpd  (%rax,%rsi,1), %ymm8, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  32(%rax,%rsi,1), %ymm8, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%rax,%rsi,1), %ymm8, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  96(%rax,%rsi,1), %ymm8, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $8,   %rdx              # next A element
    addq    %r15, %rax              # next B row
    decq    %rdi
    jnz     .Lk16\@
.Ls16\@:
    vmovupd %ymm0, (%r11,%rsi,1)
    vmovupd %ymm1, 32(%r11,%rsi,1)
    vmovupd %ymm2, 64(%r11,%rsi,1)
    vmovupd %ymm3, 96(%r11,%rsi,1)
    addq    $128, %rsi
    subq    $16,  %rcx
    jmp     .Lc16\@

.Lc8\@:
    cmpq    $8, %rcx
    jb      .Lc4\@
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %r10, %rdx
    movq    %r14, %rax
    testq   %r9,  %r9
    jz      .Ls8\@
    movq    %r9,  %rdi
.Lk8\@:
    vbroadcastsd (%rdx), %ymm8
    vmulpd  (%rax,%rsi,1), %ymm8, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  32(%rax,%rsi,1), %ymm8, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $8,   %rdx
    addq    %r15, %rax
    decq    %rdi
    jnz     .Lk8\@
.Ls8\@:
    vmovupd %ymm0, (%r11,%rsi,1)
    vmovupd %ymm1, 32(%r11,%rsi,1)
    addq    $64,  %rsi
    subq    $8,   %rcx
    jmp     .Lc8\@

.Lc4\@:
    cmpq    $4, %rcx
    jb      .Ltl\@
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rdx
    movq    %r14, %rax
    testq   %r9,  %r9
    jz      .Ls4\@
    movq    %r9,  %rdi
.Lk4\@:
    vbroadcastsd (%rdx), %ymm8
    vmulpd  (%rax,%rsi,1), %ymm8, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $8,   %rdx
    addq    %r15, %rax
    decq    %rdi
    jnz     .Lk4\@
.Ls4\@:
    vmovupd %ymm0, (%r11,%rsi,1)
    addq    $32,  %rsi
    subq    $4,   %rcx
    jmp     .Lc4\@

.Ltl\@:
    testq   %rcx, %rcx
    jz      .Lrowdone\@
.Ltj\@:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %rdx
    movq    %r14, %rax
    testq   %r9,  %r9
    jz      .Lts\@
    movq    %r9,  %rdi
.Lkt\@:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rax,%rsi,1), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8,   %rdx
    addq    %r15, %rax
    decq    %rdi
    jnz     .Lkt\@
.Lts\@:
    vmovsd  %xmm0, (%r11,%rsi,1)
    addq    $8,   %rsi
    decq    %rcx
    jnz     .Ltj\@

.Lrowdone\@:
    addq    %r15, %r11              # advance to next C row
    addq    %r8,  %r10              # advance to next A row
    decq    %r12
    jnz     .Lmrow\@
.Lmdone\@:
    .endm

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# System V register args: ni=%rdi nj=%rsi nk=%rdx nl=%rcx nm=%r8 E=%r9
# Stack args (after return address):
#   8:A  16:B  24:F  32:C  40:D  48:G   (offsets at function entry)
# ---------------------------------------------------------------------------

    .globl  mm3
    .type   mm3, @function
    .p2align 4
mm3:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp               # local storage for dims + E

    # spill register arguments
    movq    %rdi, 0(%rsp)           # ni
    movq    %rsi, 8(%rsp)           # nj
    movq    %rdx, 16(%rsp)          # nk
    movq    %rcx, 24(%rsp)          # nl
    movq    %r8,  32(%rsp)          # nm
    movq    %r9,  40(%rsp)          # E

    # ---- stage 1: E = A * B   (m=ni, n=nj, k=nk)
    movq    %r9,  %rdi              # C = E
    movq    88(%rsp),  %rsi         # A
    movq    96(%rsp),  %rdx         # B
    movq    0(%rsp),   %rcx         # m = ni
    movq    8(%rsp),   %r8          # n = nj
    movq    16(%rsp),  %r9          # k = nk
    MATMUL

    # ---- stage 2: F = C * D   (m=nj, n=nl, k=nm)
    movq    104(%rsp), %rdi         # C = F
    movq    112(%rsp), %rsi         # A = C
    movq    120(%rsp), %rdx         # B = D
    movq    8(%rsp),   %rcx         # m = nj
    movq    24(%rsp),  %r8          # n = nl
    movq    32(%rsp),  %r9          # k = nm
    MATMUL

    # ---- stage 3: G = E * F   (m=ni, n=nl, k=nj)
    movq    128(%rsp), %rdi         # C = G
    movq    40(%rsp),  %rsi         # A = E
    movq    104(%rsp), %rdx         # B = F
    movq    0(%rsp),   %rcx         # m = ni
    movq    24(%rsp),  %r8          # n = nl
    movq    8(%rsp),   %r9          # k = nj
    MATMUL

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
