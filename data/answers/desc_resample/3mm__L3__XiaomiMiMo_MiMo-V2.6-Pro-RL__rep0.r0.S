/*
 * mm3 : G = (A * B) * (C * D)
 *
 *      E = A * B    (ni x nk) * (nk x nj) -> ni x nj      [scratch]
 *      F = C * D    (nj x nm) * (nm x nl) -> nj x nl      [scratch]
 *      G = E * F    (ni x nj) * (nj x nl) -> ni x nl      [output]
 *
 * All matrices are stored row-major.
 *
 * Each product is computed with the same kernel:
 *
 *      for (i = 0; i < rows; i++)
 *          for (jb = 0; jb < ncol; jb += BLOCK) {
 *              for (j = 0; j < BLOCK; j++) dst[i*ncol+jb+j] = 0;
 *              for (k = 0; k < nsum; k++) {
 *                  double s = left[i*nsum + k];
 *                  for (j = 0; j < BLOCK; j++)
 *                      dst[i*ncol+jb+j] += s * right[k*ncol+jb+j];
 *              }
 *          }
 *
 * The j-loop is vectorised; a whole strip of the destination row is kept in
 * AVX register accumulators across the entire k-loop (so src/dst memory is
 * touched only once per output element).  All memory operands are 4 or 8
 * contiguous doubles, so accesses never cross a 64-byte cache line.
 * Right and dst are always accessed with a 4-double (32 B) granularity in a
 * contiguous direction, which keeps the streaming behaviour sane.
 *
 * Register use inside the kernel macro:
 *      r12 = rows   r13 = nsum   r14 = ncol
 *      r15 = left   rbx = right  rbp = dst
 *      rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11 = temporaries (no calls made)
 */

        .text
        .p2align 4

/* ------------------------------------------------------------------------ */
/*  KMMKERNEL: dst = left * right   (rows x nsum) * (nsum x ncol)            */
/*             P is used to make the labels unique.                          */
/* ------------------------------------------------------------------------ */
        .macro  KMMKERNEL P

        xor     %rsi, %rsi                     /* i = 0 */
.Lmk_row\P:
        cmp     %r12, %rsi
        jge     .Lmk_end\P

        mov     %rsi, %rax
        imul    %r13, %rax                     /* i * nsum */
        lea     (%r15,%rax,8), %r10            /* left row i                */

        mov     %rsi, %rax
        imul    %r14, %rax                     /* i * ncol */
        lea     (%rbp,%rax,8), %rdi            /* dst row i                 */

        xor     %r9, %r9                       /* jb = 0 */

.Lmk_blk\P:
        mov     %r14, %rax
        sub     %r9, %rax                      /* columns left in this row */
        jle     .Lmk_rnext\P
        cmp     $4, %rax
        jl      .Lmk_scalar\P                  /* 1 .. 3 columns            */
        cmp     $16, %rax
        jl      .Lmk_blk4\P                    /* 4 .. 15 columns           */

/* ----------------------- 16 column block (4 accumulators) --------------- */
.Lmk_blk16\P:
        mov     %r10, %r8                      /* scan over left[i][*]      */
        lea     (%rbx,%r9,8), %rdx             /* scan over right[*][jb]    */
        mov     %r14, %r11
        shl     $3, %r11                       /* bytes per row of right    */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     %r13, %rcx
        shr     $1, %rcx                       /* nsum / 2                  */
        jz      .Lmk_16odd\P

.Lmk_16pair\P:                                  /* two k steps per iteration */
        vbroadcastsd    (%r8), %ymm4
        vbroadcastsd    8(%r8), %ymm5
        vmovupd         (%rdx),        %ymm6
        vmovupd         32(%rdx),      %ymm7
        vmulpd          %ymm4, %ymm6, %ymm6
        vmulpd          %ymm4, %ymm7, %ymm7
        vaddpd          %ymm6, %ymm0, %ymm0    /* cols jb+0  .. jb+3       */
        vaddpd          %ymm7, %ymm1, %ymm1    /* cols jb+4  .. jb+7       */
        vmovupd         (%rdx,%r11),   %ymm8
        vmovupd         32(%rdx,%r11), %ymm9
        vmulpd          %ymm5, %ymm8, %ymm8
        vmulpd          %ymm5, %ymm9, %ymm9
        vaddpd          %ymm8, %ymm2, %ymm2    /* cols jb+8  .. jb+11      */
        vaddpd          %ymm9, %ymm3, %ymm3    /* cols jb+12 .. jb+15      */
        add     $16, %r8
        lea     (%rdx,%r11,2), %rdx
        dec     %rcx
        jnz     .Lmk_16pair\P

.Lmk_16odd\P:
        test    $1, %r13                       /* one leftover k ?          */
        jz      .Lmk_16st\P
        vbroadcastsd    (%r8), %ymm4
        vmovupd         (%rdx),   %ymm6
        vmovupd         32(%rdx), %ymm7
        vmulpd          %ymm4, %ymm6, %ymm6
        vmulpd          %ymm4, %ymm7, %ymm7
        vaddpd          %ymm6, %ymm0, %ymm0
        vaddpd          %ymm7, %ymm1, %ymm1

.Lmk_16st\P:
        vmovupd %ymm0, (%rdi,%r9,8)
        vmovupd %ymm1, 32(%rdi,%r9,8)
        add     $16, %r9
        jmp     .Lmk_blk\P

/* ----------------------- 4 column block (1 accumulator) ----------------- */
.Lmk_blk4\P:
        mov     %r10, %r8
        lea     (%rbx,%r9,8), %rdx
        mov     %r14, %r11
        shl     $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r13, %rcx
        shr     $1, %rcx
        jz      .Lmk_4odd\P

.Lmk_4pair\P:
        vbroadcastsd    (%r8), %ymm1
        vbroadcastsd    8(%r8), %ymm2
        vmovupd         (%rdx),        %ymm3
        vmulpd          %ymm1, %ymm3, %ymm3
        vaddpd          %ymm3, %ymm0, %ymm0
        vmovupd         (%rdx,%r11),   %ymm3
        vmulpd          %ymm2, %ymm3, %ymm3
        vaddpd          %ymm3, %ymm0, %ymm0
        add     $16, %r8
        lea     (%rdx,%r11,2), %rdx
        dec     %rcx
        jnz     .Lmk_4pair\P

.Lmk_4odd\P:
        test    $1, %r13
        jz      .Lmk_4st\P
        vbroadcastsd    (%r8), %ymm1
        vmovupd         (%rdx), %ymm3
        vmulpd          %ymm1, %ymm3, %ymm3
        vaddpd          %ymm3, %ymm0, %ymm0

.Lmk_4st\P:
        vmovupd %ymm0, (%rdi,%r9,8)
        add     $4, %r9
        jmp     .Lmk_blk\P

/* ----------------------- scalar tail (1 .. 3 columns) ------------------- */
.Lmk_scalar\P:
        mov     %r10, %r8
        lea     (%rbx,%r9,8), %rdx
        mov     %r14, %r11
        shl     $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
        mov     %r13, %rcx
.Lmk_sk\P:
        vmovsd  (%rdx), %xmm1
        vmulsd  (%r8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %r8
        add     %r11, %rdx
        dec     %rcx
        jnz     .Lmk_sk\P
        vmovsd  %xmm0, (%rdi,%r9,8)
        inc     %r9
        jmp     .Lmk_blk\P

.Lmk_rnext\P:
        inc     %rsi
        jmp     .Lmk_row\P

.Lmk_end\P:
        .endm

/* ------------------------------------------------------------------------ */
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        /*
         * Save everything in the local frame.
         * 6 pushes (48 B) + 96 B frame = 144 B, hence the stack arguments
         * (arg 7 … arg 12) live at 152(%rsp) … 192(%rsp).
         */
        mov     %rdi,  0(%rsp)                 /* ni */
        mov     %rsi,  8(%rsp)                 /* nj */
        mov     %rdx, 16(%rsp)                 /* nk */
        mov     %rcx, 24(%rsp)                 /* nl */
        mov     %r8,  32(%rsp)                 /* nm */
        mov     %r9,  40(%rsp)                 /* E  */
        mov     152(%rsp), %rax
        mov     %rax, 48(%rsp)                 /* A  */
        mov     160(%rsp), %rax
        mov     %rax, 56(%rsp)                 /* B  */
        mov     168(%rsp), %rax
        mov     %rax, 64(%rsp)                 /* F  */
        mov     176(%rsp), %rax
        mov     %rax, 72(%rsp)                 /* C  */
        mov     184(%rsp), %rax
        mov     %rax, 80(%rsp)                 /* D  */
        mov     192(%rsp), %rax
        mov     %rax, 88(%rsp)                 /* G  */

        /* ---------------- E = A * B : (ni x nk) * (nk x nj) -------------- */
        mov     0(%rsp), %r12                  /* rows = ni */
        mov     16(%rsp), %r13                 /* nsum = nk */
        mov     8(%rsp), %r14                  /* ncol = nj */
        mov     48(%rsp), %r15                 /* left  = A */
        mov     56(%rsp), %rbx                 /* right = B */
        mov     40(%rsp), %rbp                 /* dst   = E */
        KMMKERNEL 1

        /* ---------------- F = C * D : (nj x nm) * (nm x nl) -------------- */
        mov     8(%rsp), %r12                  /* rows = nj */
        mov     32(%rsp), %r13                 /* nsum = nm */
        mov     24(%rsp), %r14                 /* ncol = nl */
        mov     72(%rsp), %r15                 /* left  = C */
        mov     80(%rsp), %rbx                 /* right = D */
        mov     64(%rsp), %rbp                 /* dst   = F */
        KMMKERNEL 2

        /* ---------------- G = E * F : (ni x nj) * (nj x nl) -------------- */
        mov     0(%rsp), %r12                  /* rows = ni */
        mov     8(%rsp), %r13                  /* nsum = nj */
        mov     24(%rsp), %r14                 /* ncol = nl */
        mov     40(%rsp), %r15                 /* left  = E */
        mov     64(%rsp), %rbx                 /* right = F */
        mov     88(%rsp), %rbp                 /* dst   = G */
        KMMKERNEL 3

        vzeroupper
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3
