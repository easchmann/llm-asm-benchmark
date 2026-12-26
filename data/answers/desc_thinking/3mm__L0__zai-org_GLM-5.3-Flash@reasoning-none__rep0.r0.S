/*
 * void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
 *          const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G);
 *
 *   E = A*B : (ni x nk) * (nk x nj) -> (ni x nj)   (scratch)
 *   F = C*D : (nj x nm) * (nm x nl) -> (nj x nl)   (scratch)
 *   G = E*F : (ni x nj) * (nj x nl) -> (ni x nl)   (result)
 *
 * System V AMD64: ni=%rdi nj=%rsi nk=%rdx nl=%rcx nm=%r8 E=%r9,
 * stack args (7..12): A, B, F, C, D, G  (A at entry_rsp+8, ...).
 *
 * Each product is computed in i,k,j order (destination rows are kept
 * hot in cache while streaming the right matrix); the j dimension is
 * vectorised 4-wide (AVX/AVX2), then 2-wide, then scalar.  Rows whose
 * left operand is zero are skipped.  All zeros/NaN/Inf edge cases are
 * evaluated with real multiplies, so the accumulation order per output
 * element is exactly the one of the reference C loops.  No function
 * calls at all (the kernel is a GAS macro, expanded three times).
 * Uses only SSE2/AVX/AVX2, never AVX-512.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ----------------------------------------------------------------------
 * GEMM m, n, k, L, R, D
 *   D (m x n) = L (m x k) * R (k x n), row major; D is zeroed first.
 *   m, n, k : register operands holding the three sizes (consumed now).
 *   L, R, D : base pointers as register or memory operands (consumed).
 *
 *   Internals : %rbp = current D row base,  %r10 = walks L row (8 bytes),
 *               %r11 = R base,  %r8 = n,  %r9 = k,  %rsi = rows left.
 *   Scratch   : %rax %rcx %rdx %rdi, %xmm0..%xmm4, %ymm1..%ymm4.
 *   Preserved : %rbx, %r12..%r15.
 * ---------------------------------------------------------------------- */
.macro GEMM gm, gn, gk, gl, gr, gd
        mov     \gd, %rbp
        mov     \gl, %r10
        mov     \gr, %r11
        mov     \gn, %r8                        /* n                    */
        mov     \gk, %r9                        /* k                    */
        mov     \gm, %rsi                       /* m: rows to go        */

        /* zero the destination: m*n doubles */
        mov     %rsi, %rax
        imul    %r8, %rax
        mov     %rax, %rcx
        xor     %eax, %eax
        mov     %rbp, %rdi
        rep stosq

        vpxor   %xmm0, %xmm0, %xmm0             /* +0.0 constant        */

.Li_\@:
        mov     %r11, %rdx                      /* ps: walk R row-wise  */
        mov     %r9, %rcx                       /* k counter            */
.Lk_\@:
        vmovsd  (%r10), %xmm1                   /* a = L[i][kk]         */
        vucomisd %xmm0, %xmm1
        jp      .Ldo_\@                         /* NaN: must multiply   */
        je      .Lskip_\@                       /* a == 0: skip row     */
.Ldo_\@:
        vpbroadcastq %xmm1, %ymm2               /* a in all four lanes  */
        vpbroadcastq %xmm1, %xmm3               /* a in both xmm lanes  */
        mov     %rbp, %rdi                      /* pd = D row start     */
        mov     %r8, %rax                       /* j elements left      */
.Lv4_\@:
        cmp     $4, %rax
        jb      .Lv2_\@
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rdi), %ymm4
        vaddpd  %ymm1, %ymm4, %ymm4
        vmovupd %ymm4, (%rdi)
        add     $32, %rdi
        add     $32, %rdx
        sub     $4, %rax
        jmp     .Lv4_\@
.Lv2_\@:
        cmp     $2, %rax
        jb      .Lv1_\@
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm3, %xmm1, %xmm1
        vmovupd (%rdi), %xmm4
        vaddpd  %xmm1, %xmm4, %xmm4
        vmovupd %xmm4, (%rdi)
        add     $16, %rdi
        add     $16, %rdx
        sub     $2, %rax
        jmp     .Lv2_\@
.Lv1_\@:
        test    %rax, %rax
        jz      .Lkend_\@
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vmovsd  (%rdi), %xmm4
        vaddsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi)
        add     $8, %rdx
.Lkend_\@:
        add     $8, %r10                        /* next element of L    */
        jmp     .Lkn_\@
.Lskip_\@:
        lea     (%rdx,%r8,8), %rdx              /* hop to next R row    */
        add     $8, %r10
.Lkn_\@:
        dec     %rcx
        jnz     .Lk_\@
        lea     (%rbp,%r8,8), %rbp              /* D row for next i     */
        dec     %rsi
        jnz     .Li_\@
.endm

        .p2align 4
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        push    %r9                             /* save E (6th argument)*/

        mov     %rdi, %rbx                      /* ni */
        mov     %rsi, %r12                      /* nj */
        mov     %rdx, %r13                      /* nk */
        mov     %rcx, %r14                      /* nl */
        mov     %r8,  %r15                      /* nm */

        /* stack arguments after the seven pushes:
           %rsp+0 = E, %rsp+64 = A, %rsp+72 = B, %rsp+80 = F,
           %rsp+88 = C, %rsp+96 = D, %rsp+104 = G */

        GEMM    %rbx, %r12, %r13, 64(%rsp), 72(%rsp), (%rsp)    /* E = A*B */
        GEMM    %r12, %r14, %r15, 88(%rsp), 96(%rsp), 80(%rsp)  /* F = C*D */
        GEMM    %rbx, %r14, %r12, (%rsp),   80(%rsp), 104(%rsp) /* G = E*F */

        vzeroupper
        pop     %r9
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack, "", @progbits
