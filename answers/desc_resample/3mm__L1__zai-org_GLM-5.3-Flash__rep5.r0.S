# mm3 implements:
#   E = A * B  (ni x nk) * (nk x nj)  -> E (ni x nj)
#   F = C * D  (nj x nm) * (nm x nl)  -> F (nj x nl)
#   G = E * F  (ni x nj) * (nj x nl)  -> G (ni x nl)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64:
#   ni -> rdi, nj -> rsi, nk -> rdx, nl -> rcx, nm -> r8, E -> r9
#   A -> 8(rsp), B -> 16(rsp), F -> 24(rsp), C -> 32(rsp), D -> 40(rsp), G -> 48(rsp)
#   (relative to rsp *before* any push, which points at the return address)

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Macro: MM dst, lhs, rhs, M, N, K
#   dst (M x N) = lhs (M x K) * rhs (K x N), all row-major, contiguous rows.
#
# Register contract:
#   \dst, \lhs, \rhs : pointer registers, only read (never modified)
#   \M               : row count, used as a decrementing counter (destroyed)
#   \N               : column count, preserved
#   \K               : inner-dimension count, transformed into the rhs
#                      end-of-matrix pointer (destroyed)
#   Scratch regs used: rax, rcx, r8, r10, r11   (rax/rcx hold running pointers)
#   Scratch vectors : ymm0 (zero), ymm1 (broadcast lhs element), ymm2, ymm3
#
# Row i of dst is zeroed, then for each k the broadcast lhs[i][k] is
# multiplied across row k of rhs and accumulated into dst row i.
# ---------------------------------------------------------------------------
.macro MM dst, lhs, rhs, M, N, K
    # \K <- \rhs + 8*N*K  (byte offset of one-past-the-end of rhs)
    movq    \N, %r10
    shlq    $3, %r10
    imulq   \K, %r10
    leaq    (\rhs, %r10, 1), \K
    movq    \dst, %rax          # rax: current dst row base
    movq    \lhs, %rcx          # rcx: running pointer over all lhs elements
.Lil\@:
    # ---- zero current dst row (rax .. rax + 8*N) --------------------------
    movq    %rax, %r8
    movq    \N, %r11
.Lzl\@:
    cmpq    $4, %r11
    jl      .Lzs\@
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    subq    $4, %r11
    jmp     .Lzl\@
.Lzs\@:
    testq   %r11, %r11
    jz      .Lkd\@
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %r11
    jmp     .Lzs\@
.Lkd\@:
    # ---- k loop -----------------------------------------------------------
    movq    \rhs, %r8           # r8: base of current rhs row
.Lkl\@:
    vbroadcastsd (%rcx), %ymm1
    movq    \N, %r11
    subq    $3, %r11            # vector limit: r11 = N - 3
    xorl    %r10d, %r10d        # r10: element index j within the row
.Lvl\@:
    cmpq    %r11, %r10
    jae     .Lsl\@
    vmovupd (%rax,%r10,8), %ymm3
    vmulpd  (%r8,%r10,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%r10,8)
    addq    $4, %r10
    jmp     .Lvl\@
.Lsl\@:
    cmpq    \N, %r10
    jae     .Lke\@
    vmovsd  (%rax,%r10,8), %xmm3
    vmulsd  (%r8,%r10,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax,%r10,8)
    incq    %r10
    jmp     .Lsl\@
.Lke\@:
    addq    $8, %rcx            # next lhs element
    leaq    (%r8, \N, 8), %r8   # next rhs row
    cmpq    \K, %r8             # done with all K rhs rows?
    jb      .Lkl\@
    leaq    (%rax, \N, 8), %rax # next dst row
    decq    \M
    jnz     .Lil\@
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # fetch stack arguments (rsp = entry_rsp - 48 here)
    movq    56(%rsp), %r12      # A
    movq    64(%rsp), %r13      # B
    movq    72(%rsp), %r14      # F
    movq    80(%rsp), %r15      # C
    movq    88(%rsp), %rbx      # D
    movq    96(%rsp), %rbp      # G

    # spill dimensions whose registers we need as scratch
    pushq   %rcx                # nl   ->   24(rsp) below
    pushq   %r8                 # nm   ->   16(rsp) below
    pushq   %rdi                # ni   ->    8(rsp) below
    pushq   %rsi                # nj   ->    0(rsp) below

    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 stays all-zero throughout

    # ---- E (ni x nj) = A (ni x nk) * B (nk x nj) --------------------------
    # dst=%r9 (E), lhs=%r12 (A), rhs=%r13 (B), M=ni, N=nj, K=nk
    MM      %r9, %r12, %r13, %rdi, %rsi, %rdx

    # ---- F (nj x nl) = C (nj x nm) * D (nm x nl) --------------------------
    movq    0(%rsp), %rdi       # nj
    movq    24(%rsp), %rsi      # nl
    movq    16(%rsp), %rdx      # nm
    # dst=%r14 (F), lhs=%r15 (C), rhs=%rbx (D), M=nj, N=nl, K=nm
    MM      %r14, %r15, %rbx, %rdi, %rsi, %rdx

    # ---- G (ni x nl) = E (ni x nj) * F (nj x nl) --------------------------
    movq    8(%rsp), %rdi       # ni
    # %rsi still holds nl (N is preserved by MM)
    movq    0(%rsp), %rdx       # nj
    # dst=%rbp (G), lhs=%r9 (E), rhs=%r14 (F), M=ni, N=nl, K=nj
    MM      %rbp, %r9, %r14, %rdi, %rsi, %rdx

    popq    %rsi
    popq    %rdi
    popq    %r8
    popq    %rcx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, . - mm3
