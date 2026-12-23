/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G)
 *
 * SysV AMD64: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * stack (at entry): 8=A 16=B 24=F 32=C 40=D 48=G
 *
 * Three row-major matrix products, each computed as
 *   out[i*cols+j] = sum_{k<inner} X[i*inner+k] * Y[k*cols+j]
 * with the k-sum accumulated sequentially in scalar SSE2 (no FMA),
 * so the rounding order matches the reference C code exactly.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* Generic product kernel.
 * Inputs : r12=rows  r13=inner  r14=cols
 *          r15=Y base  rbx=X base  rbp=output base
 * Clobbers: rax rdx rsi rdi r8 r9 r10 r11 xmm0 xmm1
 */
        .macro MATMUL
        lea     (,%r14,8), %rdx         /* rdx = byte stride of a Y row */
        xor     %r8, %r8                /* i = 0 */
        mov     %rbx, %r11              /* rowX = X base */
.Li_\@:
        cmp     %r12, %r8
        jge     .Ldone_\@
        xor     %r9, %r9                /* j = 0 */
        mov     %r15, %rax              /* colY = Y base */
.Lj_\@:
        cmp     %r14, %r9
        jge     .Lje_\@
        xorpd   %xmm0, %xmm0            /* acc = 0.0 */
        mov     %r11, %rsi              /* px = rowX */
        mov     %rax, %rdi              /* py = colY */
        xor     %r10, %r10              /* k = 0 */
.Lk_\@:
        cmp     %r13, %r10
        jge     .Lke_\@
        movsd   (%rsi), %xmm1
        mulsd   (%rdi), %xmm1
        addsd   %xmm1, %xmm0
        add     $8, %rsi
        add     %rdx, %rdi
        inc     %r10
        jmp     .Lk_\@
.Lke_\@:
        movsd   %xmm0, (%rbp)
        add     $8, %rbp
        add     $8, %rax
        inc     %r9
        jmp     .Lj_\@
.Lje_\@:
        lea     (%r11,%r13,8), %r11     /* rowX += inner*8 */
        inc     %r8
        jmp     .Li_\@
.Ldone_\@:
        .endm

mm3:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp

        /* Save the scalar arguments and E in the local frame.
         * Frame: 0=ni 8=nj 16=nk 24=nl 32=nm 40=E
         * Stack args now at: A=104 B=112 F=120 C=128 D=136 G=144
         */
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8, 32(%rsp)
        mov     %r9, 40(%rsp)

        /* Phase 1: E[ni x nj] = A[ni x nk] * B[nk x nj] */
        mov     0(%rsp), %r12           /* rows  = ni */
        mov     16(%rsp), %r13          /* inner = nk */
        mov     8(%rsp), %r14           /* cols  = nj */
        mov     112(%rsp), %r15         /* Y = B */
        mov     104(%rsp), %rbx         /* X = A */
        mov     40(%rsp), %rbp          /* out = E */
        MATMUL

        /* Phase 2: F[nj x nl] = C[nj x nm] * D[nm x nl] */
        mov     8(%rsp), %r12           /* rows  = nj */
        mov     32(%rsp), %r13          /* inner = nm */
        mov     24(%rsp), %r14          /* cols  = nl */
        mov     136(%rsp), %r15         /* Y = D */
        mov     128(%rsp), %rbx         /* X = C */
        mov     120(%rsp), %rbp         /* out = F */
        MATMUL

        /* Phase 3: G[ni x nl] = E[ni x nj] * F[nj x nl] */
        mov     0(%rsp), %r12           /* rows  = ni */
        mov     8(%rsp), %r13           /* inner = nj */
        mov     24(%rsp), %r14          /* cols  = nl */
        mov     120(%rsp), %r15         /* Y = F */
        mov     40(%rsp), %rbx          /* X = E */
        mov     144(%rsp), %rbp         /* out = G */
        MATMUL

        add     $48, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
