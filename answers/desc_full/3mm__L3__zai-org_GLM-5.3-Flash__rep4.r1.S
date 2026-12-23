# mm3.S
# G = (A * B) * (C * D)
#   A : ni x nk,  B : nk x nj,  C : nj x nm,  D : nm x nl
#   E := A*B (ni x nj),  F := C*D (nj x nl),  G := E*F (ni x nl)
# GNU assembler, AT&T syntax, System V x86-64, Linux.
# Uses SSE2/AVX/AVX2 (no AVX-512), no external calls.

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 5

# ---------------------------------------------------------------
# Macro MATMUL dstoff, lhsoff, rhsoff, nireg, kreg, jreg
#
# Computes  dst = lhs * rhs   (dst fully overwritten)
#   lhs : nireg x kreg   row-major
#   rhs : kreg x jreg   row-major
#   dst : nireg x jreg  row-major
#
# dstoff/lhsoff/rhsoff : offsets from %rbp to the pointers
# nireg                : register holding number of rows of lhs
# kreg                 : register holding contraction length
# jreg                 : register holding row length (columns)
#
# Clobbers only caller-saved regs and YMM; uses:
#   %rdi dst row base, %rsi lhs walker, %rdx rhs row walker,
#   %rcx row counter, %rax k counter, %r9 column counter,
#   %r10/%r11 scratch, %ymm0-%ymm3.
# ---------------------------------------------------------------
.macro MATMUL dstoff, lhsoff, rhsoff, nireg, kreg, jreg
        mov     \lhsoff(%rbp), %rsi          # lhs base
        mov     \dstoff(%rbp), %rdi          # dst base
        mov     \nireg, %rcx                 # row counter
.Li\@:
        mov     \rhsoff(%rbp), %rdx          # rhs base (advanced per k)
        mov     \kreg, %rax                  # k counter

        # ---- zero dst row (dst row base in %rdi) ----
        mov     %rdi, %r10
        mov     \jreg, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
.Lzv\@:
        cmp     $8, %r9
        jb      .Lzt\@
        vmovupd %ymm0, (%r10)
        add     $32, %r10
        sub     $8, %r9
        cmp     $8, %r9
        jae     .Lzv\@
.Lzt\@:
        test    %r9, %r9
        jz      .Lzk\@
.Lz4\@:
        cmp     $4, %r9
        jb      .Lzs\@
        vmovupd %xmm0, (%r10)
        add     $16, %r10
        sub     $4, %r9
        jmp     .Lz4\@
.Lzs\@:
        vmovsd  %xmm0, (%r10)
        add     $8, %r10
        dec     %r9
        jnz     .Lzs\@
.Lzk\@:

        # ---- accumulate row: dst_row += sum_k lhs[i,k] * rhs_row_k ----
.Lk\@:
        vmovsd       (%rsi), %xmm1           # lhs[i,k]
        vbroadcastsd %xmm1, %ymm1            # scalar into all lanes
        mov     %rdi, %r10                   # dst row pointer
        mov     %rdx, %r11                   # rhs row pointer
        mov     \jreg, %r9                   # column counter
        cmp     $8, %r9
        jb      .Ljt\@
.Ljv\@:                                      # 8 doubles per iteration
        vmovupd (%r10), %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r10)
        add     $32, %r10
        add     $32, %r11
        sub     $8, %r9
        cmp     $8, %r9
        jae     .Ljv\@
.Ljt\@:
.Lj4\@:                                      # 4 doubles per iteration
        cmp     $4, %r9
        jb      .Ljs\@
        vmovupd (%r10), %xmm2
        vmovupd (%r11), %xmm3
        vmulpd  %xmm1, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vmovupd %xmm2, (%r10)
        add     $16, %r10
        add     $16, %r11
        sub     $4, %r9
        jmp     .Lj4\@
.Ljs\@:                                      # scalar remainder
        test    %r9, %r9
        jz      .Ljd\@
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
        add     $8, %r10
        add     $8, %r11
        dec     %r9
        jnz     .Ljs\@
.Ljd\@:
        lea     (%rdx, \jreg, 8), %rdx       # next rhs row
        add     $8, %rsi                     # next lhs element
        dec     %rax
        jnz     .Lk\@

        lea     (%rdi, \jreg, 8), %rdi       # next dst row (rsi already advanced)
        dec     %rcx
        jnz     .Li\@
.endm

# ---------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Args: %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E
#       stack: A, B, F, C, D, G
# ---------------------------------------------------------------
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        push    %r9                     # save E pointer at -48(%rbp)

        # keep all sizes in callee-saved registers across the three passes
        mov     %rdi, %rbx              # ni
        mov     %rsi, %r12              # nj
        mov     %rdx, %r13              # nk
        mov     %rcx, %r14              # nl
        mov     %r8,  %r15              # nm

        # E = A * B :  A is ni x nk, B is nk x nj, E is ni x nj
        MATMUL  -48, 16, 24, %rbx, %r13, %r12

        # F = C * D :  C is nj x nm, D is nm x nl, F is nj x nl
        MATMUL  32, 40, 48, %r12, %r15, %r14

        # G = E * F :  E is ni x nj, F is nj x nl, G is ni x nl
        MATMUL  56, -48, 32, %rbx, %r12, %r14

        vzeroupper
        pop     %r9
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, . - mm3
        .section .note.GNU-stack, "", @progbits
