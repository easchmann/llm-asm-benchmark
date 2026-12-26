/* mm3:  G = (A*B) * (C*D)  -- three chained row-major matrix products */

        .text
        .globl mm3
        .type mm3,@function

/*
 * Shared kernel:   X(M x N) = L(M x K) * R(K x N), all row-major.
 *
 *   Loff : local-frame slot holding the pointer to L
 *   Roff : local-frame slot holding the pointer to R
 *   Xoff : local-frame slot holding the pointer to X
 *   Mreg : register holding M   (M >= 1)
 *   Kreg : register holding K   (K >= 1)
 *   Nreg : register holding N   (N >= 1)
 *
 * Layout of the registers while the body runs:
 *   %rcx = rowStep     = 8*N   (stride of one row of X and of R)
 *   %r8  = leftRowStep = 8*K   (stride of one row of L)
 *   %rdi = end pointer of the current row of L   (k loop bound)
 *   %r11 = pointer to the current row of X
 *   %r15 = end pointer of the whole output
 *   %r9  = byte offset of the current column block inside the row
 *   %r10 = number of bytes still free in the current output row
 *   %rdx = current output block, %rsi = current right-matrix block,
 *   %rax = running pointer into the row of L.
 * (Registers %rbx/%rbp/%r12/%r13/%r14 keep the five sizes alive.)
 *
 * Accumulators are always zeroed before use, so X (in particular G) is
 * never read; everything is written before it is read in the next stage.
 * No callee is invoked anywhere: the body is expanded three times.
 */
        .macro KERNEL Loff Roff Xoff Mreg Kreg Nreg
        movq  \Kreg, %r8
        shlq  $3, %r8                 /* %r8  = 8*K = left row step        */
        movq  \Nreg, %rcx
        shlq  $3, %rcx                /* %rcx = 8*N = output/right row step*/
        movq  \Mreg, %rax
        imulq %rcx, %rax              /* %rax = M * rowStep = size of X    */
        movq  \Loff(%rsp), %rdi
        addq  %r8, %rdi               /* end of the current row of L       */
        movq  \Xoff(%rsp), %r11
        leaq  (%r11,%rax), %r15       /* end of the whole output           */

.Lrow\@:
        xorq  %r9, %r9                /* column offset: j = 0              */
        movq  %rcx, %r10              /* free bytes in this output row     */

/* ---- blocks of 8 output columns ---- */
.Lb8\@:
        cmpq  $64, %r10
        jb    .Lb4\@
        leaq  (%r11,%r9), %rdx
        movq  \Roff(%rsp), %rsi
        addq  %r9, %rsi
        movq  %rdi, %rax
        subq  %r8, %rax
        vxorpd %ymm0, %ymm0, %ymm0
        vxorpd %ymm1, %ymm1, %ymm1
.Lk8\@:
        vbroadcastsd (%rax), %ymm4
        vmulpd  (%rsi), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%rsi), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq  $8, %rax
        addq  %rcx, %rsi
        cmpq  %rdi, %rax
        jb    .Lk8\@
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm1, 32(%rdx)
        addq  $64, %r9
        subq  $64, %r10
        jmp   .Lb8\@

/* ---- one block of 4 output columns ---- */
.Lb4\@:
        cmpq  $32, %r10
        jb    .Lbs\@
        leaq  (%r11,%r9), %rdx
        movq  \Roff(%rsp), %rsi
        addq  %r9, %rsi
        movq  %rdi, %rax
        subq  %r8, %rax
        vxorpd %ymm0, %ymm0, %ymm0
.Lk4\@:
        vbroadcastsd (%rax), %ymm4
        vmulpd  (%rsi), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq  $8, %rax
        addq  %rcx, %rsi
        cmpq  %rdi, %rax
        jb    .Lk4\@
        vmovupd %ymm0, (%rdx)
        addq  $32, %r9
        subq  $32, %r10

/* ---- scalar tail: 0..3 remaining columns ---- */
.Lbs\@:
        cmpq  $8, %r10
        jb    .Lnx\@
        leaq  (%r11,%r9), %rdx
        movq  \Roff(%rsp), %rsi
        addq  %r9, %rsi
        movq  %rdi, %rax
        subq  %r8, %rax
        vxorpd %xmm0, %xmm0, %xmm0
.Lks\@:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rsi), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        addq  $8, %rax
        addq  %rcx, %rsi
        cmpq  %rdi, %rax
        jb    .Lks\@
        vmovsd  %xmm0, (%rdx)
        addq  $8, %r9
        subq  $8, %r10
        jmp   .Lbs\@

/* ---- next output row ---- */
.Lnx\@:
        addq  %r8, %rdi               /* next row of L                     */
        addq  %rcx, %r11              /* next row of X                     */
        cmpq  %r15, %r11
        jb    .Lrow\@
        .endm

mm3:
        pushq %rbx
        pushq %rbp
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq  $56, %rsp               /* entry rsp - 104, rsp 16-aligned   */

        /* copy the six stack arguments into a fixed local frame:
           0=A  8=B  16=C  24=D  32=F  40=G  48=E                          */
        movq  112(%rsp), %rax
        movq  %rax, 0(%rsp)           /* A                                 */
        movq  120(%rsp), %rax
        movq  %rax, 8(%rsp)           /* B                                 */
        movq  136(%rsp), %rax
        movq  %rax, 16(%rsp)          /* C                                 */
        movq  144(%rsp), %rax
        movq  %rax, 24(%rsp)          /* D                                 */
        movq  128(%rsp), %rax
        movq  %rax, 32(%rsp)          /* F                                 */
        movq  152(%rsp), %rax
        movq  %rax, 40(%rsp)          /* G                                 */
        movq  %r9, 48(%rsp)           /* E                                 */

        /* sizes into long-lived registers */
        movq  %rdi, %rbx              /* ni                                */
        movq  %rsi, %rbp              /* nj                                */
        movq  %rdx, %r12              /* nk                                */
        movq  %rcx, %r13              /* nl                                */
        movq  %r8,  %r14              /* nm                                */

        /* Stage 1:  E (ni x nj) = A (ni x nk) * B (nk x nj)               */
        KERNEL 0, 8, 48, %rbx, %r12, %rbp

        /* Stage 2:  F (nj x nl) = C (nj x nm) * D (nm x nl)               */
        KERNEL 16, 24, 32, %rbp, %r14, %r13

        /* Stage 3:  G (ni x nl) = E (ni x nj) * F (nj x nl)               */
        KERNEL 48, 32, 40, %rbx, %rbp, %r13

        vzeroupper
        addq  $56, %rsp
        popq  %r15
        popq  %r14
        popq  %r13
        popq  %r12
        popq  %rbp
        popq  %rbx
        ret
        .size mm3,.-mm3

        .section .note.GNU-stack,"",@progbits
