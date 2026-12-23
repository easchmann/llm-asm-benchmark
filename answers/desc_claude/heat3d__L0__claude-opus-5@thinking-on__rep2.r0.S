/* heat3d: 3-D 7-point Jacobi heat stencil, x86-64 AT&T syntax, AVX2 (no AVX-512) */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* stack slot offsets (relative to %rsp inside the body) */
        .equ    SV_TS,   0      /* remaining time steps            */
        .equ    SV_PA,   8      /* pointer A                       */
        .equ    SV_PB,  16      /* pointer B                       */
        .equ    SV_NN8, 24      /* n*n*8                           */
        .equ    SV_N8,  32      /* n*8                             */
        .equ    SV_M,   40      /* n-2  (interior extent)          */
        .equ    SV_OFF, 48      /* (n*n + n + 1)*8                 */

/*
 * SWEEP: one full Jacobi sweep  dst <- stencil(src)
 *   in : %r12 = src base pointer, %r13 = dst base pointer
 *   clobbers: rax, rdx, rsi, rdi, rbx, rbp, r8, r12, r13, r14, r15, ymm0-ymm7
 *   uses ymm15 = broadcast 0.125
 */
.macro  SWEEP
        mov     SV_OFF(%rsp), %r14
        add     %r14, %r12                  /* &src(1,1,1) */
        add     %r14, %r13                  /* &dst(1,1,1) */

        mov     SV_N8(%rsp), %rbx           /* + n*8   (j+1)  */
        mov     %rbx, %rsi
        neg     %rsi                        /* - n*8   (j-1)  */
        mov     SV_NN8(%rsp), %rdi          /* + n*n*8 (i+1)  */
        mov     %rdi, %rbp
        neg     %rbp                        /* - n*n*8 (i-1)  */

        mov     SV_M(%rsp), %r15            /* i counter */
1:                                          /* ---- i loop ---- */
        mov     SV_M(%rsp), %r14            /* j counter */
2:                                          /* ---- j loop ---- */
        mov     %r12, %rax                  /* src center ptr */
        mov     %r13, %rdx                  /* dst ptr        */
        mov     SV_M(%rsp), %r8             /* k remaining    */

        cmp     $4, %r8
        jl      4f
3:                                          /* ---- k vector loop (4 doubles) ---- */
        vmovupd (%rax), %ymm0                   /* c      */
        vaddpd  %ymm0, %ymm0, %ymm7             /* 2*c    */

        vmovupd (%rax,%rdi), %ymm3              /* i+1    */
        vmovupd (%rax,%rbp), %ymm4              /* i-1    */
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3             /* t1     */

        vmovupd (%rax,%rbx), %ymm5              /* j+1    */
        vmovupd (%rax,%rsi), %ymm6              /* j-1    */
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5             /* t2     */

        vmovupd 8(%rax), %ymm2                  /* k+1    */
        vmovupd -8(%rax), %ymm1                 /* k-1    */
        vsubpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2             /* t3     */

        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm2, %ymm2

        vaddpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx)

        add     $32, %rax
        add     $32, %rdx
        sub     $4, %r8
        cmp     $4, %r8
        jge     3b

4:                                          /* ---- k scalar tail ---- */
        test    %r8, %r8
        jz      6f
5:
        vmovsd  (%rax), %xmm0                   /* c      */
        vaddsd  %xmm0, %xmm0, %xmm7             /* 2*c    */

        vmovsd  (%rax,%rdi), %xmm3
        vmovsd  (%rax,%rbp), %xmm4
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3

        vmovsd  (%rax,%rbx), %xmm5
        vmovsd  (%rax,%rsi), %xmm6
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5

        vmovsd  8(%rax), %xmm2
        vmovsd  -8(%rax), %xmm1
        vsubsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2

        vmulsd  %xmm15, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm2, %xmm2

        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)

        add     $8, %rax
        add     $8, %rdx
        dec     %r8
        jnz     5b
6:
        add     %rbx, %r12                  /* next j row */
        add     %rbx, %r13
        dec     %r14
        jnz     2b

        lea     (%r12,%rbx,2), %r12         /* skip 2 boundary rows -> next i plane */
        lea     (%r13,%rbx,2), %r13
        dec     %r15
        jnz     1b
.endm

/* void heat3d(long tsteps, long n, double *A, double *B) */
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $104, %rsp

        cmp     $3, %rsi
        jl      .Lret
        test    %rdi, %rdi
        jle     .Lret

        mov     %rdi, SV_TS(%rsp)
        mov     %rdx, SV_PA(%rsp)
        mov     %rcx, SV_PB(%rsp)

        mov     %rsi, %rax
        imul    %rsi, %rax
        shl     $3, %rax                    /* n*n*8 */
        mov     %rax, SV_NN8(%rsp)

        mov     %rsi, %rbx
        shl     $3, %rbx                    /* n*8 */
        mov     %rbx, SV_N8(%rsp)

        lea     -2(%rsi), %rcx              /* m = n-2 */
        mov     %rcx, SV_M(%rsp)

        lea     8(%rax,%rbx), %rdx          /* (n*n + n + 1)*8 */
        mov     %rdx, SV_OFF(%rsp)

        vbroadcastsd .Lc125(%rip), %ymm15   /* 0.125 */

.Ltloop:
        mov     SV_PA(%rsp), %r12
        mov     SV_PB(%rsp), %r13
        SWEEP                               /* B <- stencil(A) */

        mov     SV_PB(%rsp), %r12
        mov     SV_PA(%rsp), %r13
        SWEEP                               /* A <- stencil(B) */

        decq    SV_TS(%rsp)
        jnz     .Ltloop

.Lret:
        vzeroupper
        add     $104, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.Lc125:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
