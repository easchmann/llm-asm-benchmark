/*  mm3.S  --  G = (A*B) * (C*D)  using E and F as scratch.

    void mm3(long ni, long nj, long nk, long nl, long nm,
             double *E, const double *A, const double *B,
             double *F, const double *C, const double *D, double *G)

    Strategy:
      1) E (ni x nj) = A * B        row-wise rank-k update:
         E row i starts at 0, then for each k: Erow += A[i][k] * Brow(k)
      2) F (nj x nl) = C * D        same scheme
      3) G (ni x nl) = E * F        same scheme
    Inner loops are vectorized with AVX (4 doubles per vector), scalar
    tails handled element by element.  All accesses are unaligned-safe.
*/

        .text

/*  GEMM M, K, N, Aoff, Astr, Boff, Doff, Dstr
      M    : register holding number of rows of the first matrix
      K    : register holding shared "inner" dimension
      N    : register holding row width of second matrix (and dst row width)
      Aoff : stack offset of base pointer of first matrix   (its rows advance)
      Astr : register holding row stride (in elements) of first matrix
      Boff : stack offset of base pointer of second matrix  (streamed)
      Doff : stack offset of base pointer of destination
      Dstr : register holding row stride (in elements) of destination

    Row of second matrix = N elements  => streaming second matrix works
    because its row stride equals N.                                       */

        .macro  GEMM M, K, N, Aoff, Astr, Boff, Doff, Dstr
        movq    \Aoff(%rsp), %rdi            /* first-matrix base        */
        movq    \Doff(%rsp), %r11            /* destination base         */
        xorl    %r9d, %r9d                   /* row index = 0            */
.Lrow\@:
        movq    \Boff(%rsp), %r15            /* restart streaming B      */

        /* ---- zero destination row (r11) ---- */
        movq    %r11, %rax
        vpxor   %ymm4, %ymm4, %ymm4
        movq    \N, %rcx
        shrq    $2, %rcx
        jz      .Lz2\@
.Lz1\@:
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .Lz1\@
.Lz2\@:
        movq    \N, %rcx
        andl    $3, %ecx
        jz      .Lz3\@
.Lzs\@:
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lzs\@
.Lz3\@:

        /* ---- for k = 0 .. K-1 : dstrow += A[row][k] * Brow(k) ---- */
        xorl    %edx, %edx
.Lk\@:
        cmpq    \K, %rdx
        je      .Lre\@
        vbroadcastsd (%rdi,%rdx,8), %ymm0
        movq    %r11, %rsi                   /* dst row start            */
        movq    \N, %rcx
        shrq    $2, %rcx
        jz      .Lkt\@
.Lj\@:
        vmulpd  (%r15), %ymm0, %ymm1
        vaddpd  %ymm1, (%rsi), %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        addq    $32, %r15
        decq    %rcx
        jnz     .Lj\@
.Lkt\@:
        movq    \N, %rcx
        andl    $3, %ecx
        jz      .Lkk\@
.Lkl\@:
        vmulsd  (%r15), %xmm0, %xmm1
        vaddsd  %xmm1, (%rsi), %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %r15
        decq    %rcx
        jnz     .Lkl\@
.Lkk\@:
        incq    %rdx
        jmp     .Lk\@
.Lre\@:
        /* advance first-matrix row pointer and destination row pointer */
        movq    \Astr, %rcx
        shlq    $3, %rcx
        addq    %rcx, %rdi
        movq    \Dstr, %rcx
        shlq    $3, %rcx
        addq    %rcx, %r11
        incq    %r9
        cmpq    \M, %r9
        jb      .Lrow\@
        .endm

/*
   Stack layout after the seven pushes (7 * 8 = 56 bytes):
        [rsp+ 0] saved rbx
        [rsp+ 8] saved rbp
        [rsp+16] saved r12
        [rsp+24] saved r13
        [rsp+32] saved r14
        [rsp+40] saved r15
        [rsp+48] saved r9  = E
        [rsp+56] return address
        [rsp+64] A        [rsp+72] B
        [rsp+80] F   [rsp+88] C        [rsp+96] D     [rsp+104] G
*/

        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        pushq   %r9                          /* E                        */
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbp
        pushq   %rbx

        movq    %rdi, %rbx                   /* rbx = ni                 */
        movq    %rsi, %rbp                   /* rbp = nj                 */
        movq    %rdx, %r12                   /* r12 = nk                 */
        movq    %rcx, %r13                   /* r13 = nl                 */
        movq    %r8,  %r14                   /* r14 = nm                 */

        /* Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)              */
        GEMM    %rbx, %r12, %rbp, 64, %r12, 72, 48, %rbp

        /* Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)              */
        GEMM    %rbp, %r14, %r13, 88, %r14, 96, 80, %r13

        /* Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)              */
        GEMM    %rbx, %rbp, %r13, 48, %rbp, 80, 104, %r13

        popq    %rbx
        popq    %rbp
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret

        .size   mm3, . - mm3
