    .text
    .globl mm3
    .type mm3, @function

/* void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D, double *G)

   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
   entry stack:  8(%rsp)=A 16=B 24=F 32=C 40=D 48=G
   after 6 pushes + 56 bytes  => add 104 to each offset
*/

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdi,  0(%rsp)           /* ni */
    movq    %rsi,  8(%rsp)           /* nj */
    movq    %rdx, 16(%rsp)           /* nk */
    movq    %rcx, 24(%rsp)           /* nl */
    movq    %r8,  32(%rsp)           /* nm */
    movq    %r9,  40(%rsp)           /* E  */
    movq    128(%rsp), %rax          /* F  */
    movq    %rax, 48(%rsp)

    /* ---- E = A * B : M=ni, N=nj, K=nk ---- */
    movq      0(%rsp), %r13
    movq      8(%rsp), %r14
    movq     16(%rsp), %r15
    movq     40(%rsp), %rdi          /* E */
    movq    112(%rsp), %rsi          /* A */
    movq    120(%rsp), %rdx          /* B */
    call    .Lgemm

    /* ---- F = C * D : M=nj, N=nl, K=nm ---- */
    movq      8(%rsp), %r13
    movq     24(%rsp), %r14
    movq     32(%rsp), %r15
    movq     48(%rsp), %rdi          /* F */
    movq    136(%rsp), %rsi          /* C */
    movq    144(%rsp), %rdx          /* D */
    call    .Lgemm

    /* ---- G = E * F : M=ni, N=nl, K=nj ---- */
    movq      0(%rsp), %r13
    movq     24(%rsp), %r14
    movq      8(%rsp), %r15
    movq    152(%rsp), %rdi          /* G */
    movq     40(%rsp), %rsi          /* E */
    movq     48(%rsp), %rdx          /* F */
    call    .Lgemm

    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* local subroutine: Cm[M x N] = Am[M x K] * Bm[K x N]
   in: rdi=Cm rsi=Am rdx=Bm r13=M r14=N r15=K          */
.Lgemm:
    testq   %r13, %r13
    jle     .Lgemm_done
    movq    %r14, %r11
    shlq    $3, %r11                 /* ldc/ldb bytes = N*8 */
    movq    %r15, %r10
    shlq    $3, %r10                 /* lda bytes = K*8 */

    movq    %rdi, %rax               /* crow */
    movq    %rsi, %r9                /* arow */
    xorq    %rcx, %rcx               /* i */

.Li_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbx, %rbx
    movq    %r14, %rbp
    andq    $-4, %rbp
.Lzero4:
    cmpq    %rbp, %rbx
    jge     .Lzero1
    vmovupd %ymm0, (%rax,%rbx,8)
    addq    $4, %rbx
    jmp     .Lzero4
.Lzero1:
    cmpq    %r14, %rbx
    jge     .Lzero_done
    vmovsd  %xmm0, (%rax,%rbx,8)
    incq    %rbx
    jmp     .Lzero1
.Lzero_done:

    movq    %rdx, %r8                /* brow */
    xorq    %rbx, %rbx               /* k */
.Lk_loop:
    cmpq    %r15, %rbx
    jge     .Lk_done
    vbroadcastsd (%r9,%rbx,8), %ymm1

    xorq    %rbp, %rbp
    movq    %r14, %rdi
    andq    $-16, %rdi
.Lj16:
    cmpq    %rdi, %rbp
    jge     .Lj4_setup
    vmulpd    (%r8,%rbp,8), %ymm1, %ymm2
    vmulpd  32(%r8,%rbp,8), %ymm1, %ymm3
    vmulpd  64(%r8,%rbp,8), %ymm1, %ymm4
    vmulpd  96(%r8,%rbp,8), %ymm1, %ymm5
    vaddpd    (%rax,%rbp,8), %ymm2, %ymm2
    vaddpd  32(%rax,%rbp,8), %ymm3, %ymm3
    vaddpd  64(%rax,%rbp,8), %ymm4, %ymm4
    vaddpd  96(%rax,%rbp,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%rax,%rbp,8)
    vmovupd %ymm3, 32(%rax,%rbp,8)
    vmovupd %ymm4, 64(%rax,%rbp,8)
    vmovupd %ymm5, 96(%rax,%rbp,8)
    addq    $16, %rbp
    jmp     .Lj16
.Lj4_setup:
    movq    %r14, %rdi
    andq    $-4, %rdi
.Lj4:
    cmpq    %rdi, %rbp
    jge     .Lj1
    vmulpd  (%r8,%rbp,8), %ymm1, %ymm2
    vaddpd  (%rax,%rbp,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rbp,8)
    addq    $4, %rbp
    jmp     .Lj4
.Lj1:
    cmpq    %r14, %rbp
    jge     .Lj_done
    vmovsd  (%r8,%rbp,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%rbp,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%rbp,8)
    incq    %rbp
    jmp     .Lj1
.Lj_done:
    addq    %r11, %r8
    incq    %rbx
    jmp     .Lk_loop
.Lk_done:
    addq    %r11, %rax
    addq    %r10, %r9
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Li_loop

.Lgemm_done:
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
