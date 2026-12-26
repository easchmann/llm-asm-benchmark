/* mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *    E = A * B   ni x nk  *  nk x nj   -> ni x nj
 *    F = C * D   nj x nm  *  nm x nl   -> nj x nl
 *    G = E * F   ni x nj  *  nj x nl   -> ni x nl
 *
 * All matrices are row-major, double precision.  E and F are scratch.
 *
 * Kernel:  for a block of 4 output rows, columns are processed in blocks of
 * 8 (two YMM accumulators per row), the inner product being accumulated over
 * the whole inner dimension in registers.  The left operand is broadcast once
 * per row/inner iteration, the right operand is read with 2 unaligned loads
 * per inner iteration, i.e. only once for 4 output rows.  A 4-wide column
 * block handles the next 4 columns, and a scalar path handles the last 1..3
 * columns; trailing rows (1..3) run through a single-row version of the same
 * code.  Every element of every matrix is touched exactly once by the writer.
 *
 * Register convention used by the matmul macros:
 *   %r12 = nrow          (rows of dst/left)   preserved by the macros
 *   %r13 = ncol          (cols of dst/right)  preserved
 *   %r14 = ninner        (inner dimension)    preserved
 *   %r15 = &right[0][0]                        preserved
 *   %rdi = &left [block row 0][0]               updated
 *   %rsi = &dst  [block row 0][0]               updated
 *   %r10 = rows remaining                       updated
 *   %rax,%rbx,%rcx = left rows 1..3 of the block
 *   %r9  = column index in "doubles",  %rdx,%r8 = inner loop indices
 *   %r11,%rbp = scratch,  %ymm0..%ymm7 = accumulators,
 *   %ymm8..%ymm10 temps,  %xmm0/%xmm1 = scalar tail temps
 */

        .text

/* ---------------------------------------------------------- acc8 ----- */
/* acc8  aptr, acc0, acc1 : one row, 8 columns (2 ymm)                    */
        .macro  acc8   aptr, acc0, acc1
        vbroadcastsd    (\aptr, %rdx, 8), %ymm8
        vmulpd          (%r15, %r8, 8), %ymm8, %ymm9
        vmulpd          32(%r15, %r8, 8), %ymm8, %ymm10
        vaddpd          %ymm9, \acc0, \acc0
        vaddpd          %ymm10, \acc1, \acc1
        .endm

/* ---------------------------------------------------------- acc4 ----- */
/* acc4  aptr, acc0 : one row, 4 columns (1 ymm)                          */
        .macro  acc4   aptr, acc0
        vbroadcastsd    (\aptr, %rdx, 8), %ymm8
        vmulpd          (%r15, %r8, 8), %ymm8, %ymm9
        vaddpd          %ymm9, \acc0, \acc0
        .endm

/* ---------------------------------------------------------- scol ----- */
/* scol  aptr, dptr : one row, one remaining column (scalar tail)         */
        .macro  scol   aptr, dptr
        xor     %rdx, %rdx
        mov     %r9, %r8
        vxorpd  %xmm0, %xmm0, %xmm0
9:      vmovsd  (\aptr, %rdx, 8), %xmm1
        vmulsd  (%r15, %r8, 8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $1, %rdx
        add     %r13, %r8
        cmp     %r14, %rdx
        jne     9b
        vmovsd  %xmm0, (\dptr, %r9, 8)
        .endm

/* ---------------------------------------------------------- MAT4 ----- */
/* four output rows;  leaves %r10 = rows still to do (0..3)               */
        .macro  MAT4
        lea     (, %r14, 8), %rbp               /* lrow = ninner*8        */
        lea     (%rdi, %rbp), %rax              /* left rows 1..3         */
        lea     (%rax, %rbp), %rbx
        lea     (%rbx, %rbp), %rcx

1:      cmp     $4, %r10
        jb      8f

        mov     %r13, %r11                      /* 8*floor(ncol/8)        */
        and     $-8, %r11
        xor     %r9, %r9                        /* column index           */

        /* ---- 8-wide column blocks ------------------------------------ */
2:      cmp     %r11, %r9
        jae     4f
        xor     %rdx, %rdx
        mov     %r9, %r8
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
3:      acc8    %rdi, %ymm0, %ymm1
        acc8    %rax, %ymm2, %ymm3
        acc8    %rbx, %ymm4, %ymm5
        acc8    %rcx, %ymm6, %ymm7
        add     $1, %rdx
        add     %r13, %r8
        cmp     %r14, %rdx
        jne     3b

        lea     (, %r13, 8), %rbp               /* drow = ncol*8          */
        vmovupd %ymm0, (%rsi, %r9, 8)           /* dst rows 0..3          */
        vmovupd %ymm1, 32(%rsi, %r9, 8)
        lea     (%rsi, %rbp), %rdx
        vmovupd %ymm2, (%rdx, %r9, 8)
        vmovupd %ymm3, 32(%rdx, %r9, 8)
        lea     (%rsi, %rbp, 2), %r8
        vmovupd %ymm4, (%r8, %r9, 8)
        vmovupd %ymm5, 32(%r8, %r9, 8)
        lea     (%r8, %rbp), %rdx
        vmovupd %ymm6, (%rdx, %r9, 8)
        vmovupd %ymm7, 32(%rdx, %r9, 8)
        add     $8, %r9
        jmp     2b

        /* ---- one 4-wide column block -------------------------------- */
4:      lea     4(%r9), %rdx
        cmp     %r13, %rdx
        ja      6f
        xor     %rdx, %rdx
        mov     %r9, %r8
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
5:      acc4    %rdi, %ymm0
        acc4    %rax, %ymm1
        acc4    %rbx, %ymm2
        acc4    %rcx, %ymm3
        add     $1, %rdx
        add     %r13, %r8
        cmp     %r14, %rdx
        jne     5b

        lea     (, %r13, 8), %rbp
        vmovupd %ymm0, (%rsi, %r9, 8)
        lea     (%rsi, %rbp), %rdx
        vmovupd %ymm1, (%rdx, %r9, 8)
        lea     (%rsi, %rbp, 2), %r8
        vmovupd %ymm2, (%r8, %r9, 8)
        lea     (%r8, %rbp), %rdx
        vmovupd %ymm3, (%rdx, %r9, 8)
        add     $4, %r9

        /* ---- remaining 1..3 columns -------------------------------- */
6:      cmp     %r13, %r9
        jae     7f
        lea     (, %r13, 8), %rbp               /* drow                   */
        scol    %rdi, %rsi                      /* row 0                  */
        lea     (%rsi, %rbp), %r11
        scol    %rax, %r11                      /* row 1                  */
        lea     (%rsi, %rbp, 2), %r11
        scol    %rbx, %r11                      /* row 2                  */
        lea     (%r11, %rbp), %r11
        scol    %rcx, %r11                      /* row 3                  */
        add     $1, %r9
        jmp     6b

        /* ---- next block of 4 rows ---------------------------------- */
7:      lea     (, %r14, 8), %rbp               /* lrow                   */
        lea     (%rdi, %rbp, 4), %rdi
        lea     (, %r13, 8), %rbp               /* drow                   */
        lea     (%rsi, %rbp, 4), %rsi
        sub     $4, %r10
        jmp     1b

8:
        .endm

/* ---------------------------------------------------------- MAT1 ----- */
/* one output row at a time (tail rows); consumes all %r10 rows           */
        .macro  MAT1
1:      test    %r10, %r10
        jz      8f

        mov     %r13, %r11
        and     $-8, %r11
        xor     %r9, %r9

        /* ---- 8-wide column blocks ---------------------------------- */
2:      cmp     %r11, %r9
        jae     4f
        xor     %rdx, %rdx
        mov     %r9, %r8
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
3:      acc8    %rdi, %ymm0, %ymm1
        add     $1, %rdx
        add     %r13, %r8
        cmp     %r14, %rdx
        jne     3b
        vmovupd %ymm0, (%rsi, %r9, 8)
        vmovupd %ymm1, 32(%rsi, %r9, 8)
        add     $8, %r9
        jmp     2b

        /* ---- one 4-wide column block ------------------------------- */
4:      lea     4(%r9), %rdx
        cmp     %r13, %rdx
        ja      6f
        xor     %rdx, %rdx
        mov     %r9, %r8
        vxorpd  %ymm0, %ymm0, %ymm0
5:      acc4    %rdi, %ymm0
        add     $1, %rdx
        add     %r13, %r8
        cmp     %r14, %rdx
        jne     5b
        vmovupd %ymm0, (%rsi, %r9, 8)
        add     $4, %r9

        /* ---- remaining 1..3 columns -------------------------------- */
6:      cmp     %r13, %r9
        jae     7f
        scol    %rdi, %rsi
        add     $1, %r9
        jmp     6b

        /* ---- next row ---------------------------------------------- */
7:      lea     (, %r14, 8), %rbp
        add     %rbp, %rdi
        lea     (, %r13, 8), %rbp
        add     %rbp, %rsi
        dec     %r10
        jmp     1b

8:
        .endm

/* ==================================================================== */
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $128, %rsp

        /* spill all arguments into local slots (args: A..G at 184..224) */
        mov     %rdi, 0x38(%rsp)                /* ni                     */
        mov     %rsi, 0x40(%rsp)                /* nj                     */
        mov     %rdx, 0x48(%rsp)                /* nk                     */
        mov     %rcx, 0x50(%rsp)                /* nl                     */
        mov     %r8,  0x58(%rsp)                /* nm                     */
        mov     %r9,  0x20(%rsp)                /* E                      */
        mov     184(%rsp), %rax
        mov     %rax, 0x00(%rsp)                /* A                      */
        mov     192(%rsp), %rax
        mov     %rax, 0x08(%rsp)                /* B                      */
        mov     200(%rsp), %rax
        mov     %rax, 0x28(%rsp)                /* F                      */
        mov     208(%rsp), %rax
        mov     %rax, 0x10(%rsp)                /* C                      */
        mov     216(%rsp), %rax
        mov     %rax, 0x18(%rsp)                /* D                      */
        mov     224(%rsp), %rax
        mov     %rax, 0x30(%rsp)                /* G                      */

        /* ================= E = A * B ================================= */
        mov     0x38(%rsp), %r12                /* nrow  = ni             */
        mov     0x40(%rsp), %r13                /* ncol  = nj             */
        mov     0x48(%rsp), %r14                /* ninner= nk             */
        mov     0x00(%rsp), %rdi                /* left  = A              */
        mov     0x08(%rsp), %r15                /* right = B              */
        mov     0x20(%rsp), %rsi                /* dst   = E              */
        mov     %r12, %r10
        MAT4
        MAT1

        /* ================= F = C * D ================================= */
        mov     0x40(%rsp), %r12                /* nrow  = nj             */
        mov     0x50(%rsp), %r13                /* ncol  = nl             */
        mov     0x58(%rsp), %r14                /* ninner= nm             */
        mov     0x10(%rsp), %rdi                /* left  = C              */
        mov     0x18(%rsp), %r15                /* right = D              */
        mov     0x28(%rsp), %rsi                /* dst   = F              */
        mov     %r12, %r10
        MAT4
        MAT1

        /* ================= G = E * F ================================= */
        mov     0x38(%rsp), %r12                /* nrow  = ni             */
        mov     0x50(%rsp), %r13                /* ncol  = nl             */
        mov     0x40(%rsp), %r14                /* ninner= nj             */
        mov     0x20(%rsp), %rdi                /* left  = E              */
        mov     0x28(%rsp), %r15                /* right = F              */
        mov     0x30(%rsp), %rsi                /* dst   = G              */
        mov     %r12, %r10
        MAT4
        MAT1

        add     $128, %rsp
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
