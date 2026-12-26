/*
 * mm2 -- PolyBench-style "2mm" chain:
 *
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]              (tmp: ni x nj)
 *   D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k]*C[k][j]    (D:   ni x nl)
 *
 * Row-major.  System V AMD64 ABI, GNU assembler (AT&T syntax).
 * Vectorized with AVX2/AVX (no AVX-512, no FMA, no calls).
 *
 * NOTE: every 32-byte vector loop is guarded with an initial test so it is
 * skipped completely when the vector part is empty (nj < 4 or nl < 4);
 * otherwise a lone vmovupd would store 32 bytes past the end of small rows.
 *
 * Register arguments: ni=%rdi nj=%rsi nk=%rdx nl=%rcx alpha=%xmm0 beta=%xmm1
 *                     tmp=%r8 A=%r9 ; stack: B=[rsp+8] C=[rsp+16] D=[rsp+24]
 */
        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp            /* two spill slots; keeps %rsp 16-byte aligned */

        /* %rsp is now (entry %rsp - 72) */
        movq    80(%rsp), %r12       /* B   (entry +  8) */
        movq    88(%rsp), %rbx       /* C   (entry + 16) */
        movq    96(%rsp), %r13       /* D   (entry + 24) */

        movq    %rdi, %r14           /* ni */
        movq    %r8,  %r15           /* tmp */
        movq    %rcx, %rbp           /* nl */
        movq    %rdx, %r10           /* nk */
        /* %rsi = nj ; %xmm0 = alpha ; %xmm1 = beta are kept */

        movq    %rsi, %rax           /* slot 0: kernel-1 row bytes = 8*nj */
        shlq    $3, %rax
        movq    %rax, (%rsp)
        movq    %rsi, %rcx           /* kernel-1 full-vector limit = 8*(nj & ~3) */
        andq    $-4, %rcx
        shlq    $3, %rcx

        vxorpd  %ymm6, %ymm6, %ymm6  /* zero constant */
        vbroadcastsd %xmm0, %ymm7    /* alpha broadcast */

/* ------------------- kernel 1: tmp = alpha * (A * B) ------------------- */
        movq    %r14, %rdi           /* row counter = ni */
        movq    %r15, %r8            /* pT: walks tmp rows */
        /* %r9 = pA: walks A element by element (A rows are contiguous) */

.Lk1row:
        movq    %r12, %r11           /* pB = B */
        movq    %r10, %rdx           /* k counter = nk */
        xorl    %eax, %eax
        testq   %rcx, %rcx           /* no full vector? skip to scalar zeroing */
        je      .Lk1zt
.Lk1zv:                              /* clear tmp row i (full vectors) */
        vmovupd %ymm6, (%r8,%rax)
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Lk1zv
.Lk1zt:                              /* clear tmp row i (tail) */
        cmpq    (%rsp), %rax
        jae     .Lk1zk
        vmovsd  %xmm6, (%r8,%rax)
        addq    $8, %rax
        jmp     .Lk1zt

.Lk1zk:
        vmovsd  (%r9), %xmm5         /* s = A[i][k] */
        vbroadcastsd %xmm5, %ymm2
        addq    $8, %r9
        xorl    %eax, %eax
        testq   %rcx, %rcx
        je      .Lk1t
.Lk1v:                               /* tmp row += s * B row (full vectors) */
        vmovupd (%r8,%rax), %ymm3
        vmulpd  (%r11,%rax), %ymm2, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax)
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Lk1v
.Lk1t:                               /* tmp row += s * B row (tail) */
        cmpq    (%rsp), %rax
        jae     .Lk1kd
        vmovsd  (%r8,%rax), %xmm3
        vmulsd  (%r11,%rax), %xmm5, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax)
        addq    $8, %rax
        jmp     .Lk1t

.Lk1kd:
        leaq    (%r11,%rsi,8), %r11  /* pB += 8*nj -> next B row */
        decq    %rdx
        jne     .Lk1zk

        xorl    %eax, %eax           /* tmp row complete: multiply by alpha */
        testq   %rcx, %rcx
        je      .Lk1st
.Lk1sv:
        vmovupd (%r8,%rax), %ymm3
        vmulpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax)
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Lk1sv
.Lk1st:
        cmpq    (%rsp), %rax
        jae     .Lk1rd
        vmulsd  (%r8,%rax), %xmm0, %xmm3
        vmovsd  %xmm3, (%r8,%rax)
        addq    $8, %rax
        jmp     .Lk1st

.Lk1rd:
        leaq    (%r8,%rsi,8), %r8    /* pT += 8*nj -> next tmp row */
        decq    %rdi
        jne     .Lk1row

/* ------------------ kernel 2: D = beta*D + tmp*C ------------------ */
        movq    %rbp, %rax
        shlq    $3, %rax
        movq    %rax, 8(%rsp)        /* slot 8: kernel-2 row bytes = 8*nl */
        movq    %rbp, %rcx           /* kernel-2 full-vector limit = 8*(nl & ~3) */
        andq    $-4, %rcx
        shlq    $3, %rcx

        movq    %r14, %rdi           /* row counter = ni */
        movq    %r15, %r8            /* pT: walks tmp rows */
        movq    %r13, %r11           /* pD: walks D rows */

.Lk2row:
        vbroadcastsd %xmm1, %ymm2    /* beta broadcast */
        xorl    %eax, %eax
        testq   %rcx, %rcx
        je      .Lk2st
.Lk2sv:                              /* D row *= beta (full vectors) */
        vmovupd (%r11,%rax), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax)
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Lk2sv
.Lk2st:                              /* D row *= beta (tail) */
        cmpq    8(%rsp), %rax
        jae     .Lk2sk
        vmulsd  (%r11,%rax), %xmm1, %xmm3
        vmovsd  %xmm3, (%r11,%rax)
        addq    $8, %rax
        jmp     .Lk2st

.Lk2sk:
        movq    %rbx, %r10           /* pC = C */
        movq    %r8,  %r9            /* pTe = current tmp row */
        movq    %rsi, %rdx           /* k counter = nj */
.Lk2k:
        vmovsd  (%r9), %xmm5         /* s = tmp[i][k] */
        vbroadcastsd %xmm5, %ymm2
        addq    $8, %r9
        xorl    %eax, %eax
        testq   %rcx, %rcx
        je      .Lk2t
.Lk2v:                               /* D row += s * C row (full vectors) */
        vmovupd (%r11,%rax), %ymm3
        vmulpd  (%r10,%rax), %ymm2, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax)
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Lk2v
.Lk2t:                               /* D row += s * C row (tail) */
        cmpq    8(%rsp), %rax
        jae     .Lk2td
        vmovsd  (%r11,%rax), %xmm3
        vmulsd  (%r10,%rax), %xmm5, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax)
        addq    $8, %rax
        jmp     .Lk2t

.Lk2td:
        leaq    (%r10,%rbp,8), %r10  /* pC += 8*nl -> next C row */
        decq    %rdx
        jne     .Lk2k
        leaq    (%r11,%rbp,8), %r11  /* pD += 8*nl -> next D row */
        leaq    (%r8,%rsi,8), %r8    /* pT += 8*nj -> next tmp row */
        decq    %rdi
        jne     .Lk2row

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
