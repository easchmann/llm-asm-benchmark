/*
 *  heat3d(long tsteps, long n, double *A, double *B)
 *
 *  x86-64, GNU assembler, AT&T syntax, System V AMD64 ABI.
 *  A, B are n*n*n double arrays, element (i,j,k) at ((i*n+j)*n+k)
 *  (last index fastest).  Only interior points 1 <= i,j,k <= n-2
 *  are written; boundary values of both arrays are left untouched.
 *
 *  Register map
 *    rbx  = A base                 rbp  = B base
 *    r12  = tsteps counter         r13  = cnt = n-2
 *    r14  = +ROW   = 8*n           r8   = -ROW
 *    r15  = +PLANE = 8*n*n         r9   = -PLANE
 *    ymm8 = 2.0 broadcast          ymm9 = 0.125 broadcast
 *    rax  = dst - src offset (per sweep)
 *    rcx  = pi  = &src[(i,0,0)], rdx = pj = &src[(i,j,0)]
 *    rsi  = cs  = &src[(i,j,k)] (current chunk)
 *    rdi  = vector / tail loop counter
 *    r10  = i counter,             r11  = j counter
 */

        /* endbr64 (raw bytes: works with any assembler revision) */
        .macro  endbr
        .byte   0xf3, 0x0f, 0x1e, 0xfa
        .endm

        /*
         * sweep SRC, DST -- one full A->B style sweep updating
         * DST[i,j,k] from SRC for all interior points.
         * Clobbers: rax, rcx, rdx, rsi, rdi, r10, r11 and ymm/xmm 0-6,10-14.
         */
        .macro  sweep SRC, DST
        movq    \DST,  %rax
        subq    \SRC,  %rax             /* rax = DST - SRC (byte offset) */
        movq    \SRC,  %rcx
        addq    %r15,  %rcx             /* rcx = &src[(1,0,0)] */
        movq    %r13,  %r10             /* i counter = n-2 */

.Li\@:
        leaq    (%rcx,%r14), %rdx       /* rdx = &src[(i,1,0)] */
        movq    %r13,  %r11             /* j counter = n-2 */

.Lj\@:
        leaq    8(%rdx), %rsi           /* rsi = &src[(i,j,1)] = cs */

        /* ---- 4-wide (AVX) rounds: (n-2)>>2 of them ---- */
        movq    %r13,  %rdi
        sarq    $2,    %rdi             /* vec = (n-2) >> 2 */
        testq   %rdi,  %rdi
        jle     .Lvskip\@

.Lv\@:
        vmovupd     (%rsi),         %ymm0       /* a = src[i,j,k..k+3] */
        vmovupd     -8(%rsi),       %ymm1       /* src[i,j,k-1] */
        vmovupd     8(%rsi),        %ymm2       /* src[i,j,k+1] */
        vmovupd     (%rsi,%r8,1),   %ymm3       /* src[i,j-1,k] */
        vmovupd     (%rsi,%r14,1),  %ymm4       /* src[i,j+1,k] */
        vmovupd     (%rsi,%r9,1),   %ymm5       /* src[i-1,j,k] */
        vmovupd     (%rsi,%r15,1),  %ymm6       /* src[i+1,j,k] */

        /* d_i = ((src[i+1] - 2*a) + src[i-1]) */
        vmulpd      %ymm8,  %ymm0,  %ymm10      /* t = 2.0 * a */
        vsubpd      %ymm10, %ymm6,  %ymm11
        vaddpd      %ymm5,  %ymm11, %ymm11
        /* d_j = ((src[j+1] - 2*a) + src[j-1]) */
        vsubpd      %ymm10, %ymm4,  %ymm12
        vaddpd      %ymm3,  %ymm12, %ymm12
        /* d_k = ((src[k+1] - 2*a) + src[k-1]) */
        vsubpd      %ymm10, %ymm2,  %ymm13
        vaddpd      %ymm1,  %ymm13, %ymm13

        /* p_i, p_j, p_k = 0.125 * d_*   (same order as the C source) */
        vmulpd      %ymm9,  %ymm11, %ymm11
        vmulpd      %ymm9,  %ymm12, %ymm12
        vmulpd      %ymm9,  %ymm13, %ymm13

        /* res = ((p_i + p_j) + p_k) + a */
        vaddpd      %ymm12, %ymm11, %ymm14
        vaddpd      %ymm13, %ymm14, %ymm14
        vaddpd      %ymm0,  %ymm14, %ymm14

        vmovupd     %ymm14, (%rsi,%rax,1)

        addq        $32, %rsi
        decq        %rdi
        jnz         .Lv\@

.Lvskip\@:
        /* ---- scalar tail: (n-2)&3 elements ---- */
        movq        %r13, %rdi
        andq        $3,   %rdi
        jle         .Ltskip\@

.Lt\@:
        vmovsd      (%rsi),         %xmm0
        vmovsd      -8(%rsi),       %xmm1
        vmovsd      8(%rsi),        %xmm2
        vmovsd      (%rsi,%r8,1),   %xmm3
        vmovsd      (%rsi,%r14,1),  %xmm4
        vmovsd      (%rsi,%r9,1),   %xmm5
        vmovsd      (%rsi,%r15,1),  %xmm6

        vmulsd      %xmm8,  %xmm0,  %xmm10
        vsubsd      %xmm10, %xmm6,  %xmm11
        vaddsd      %xmm5,  %xmm11, %xmm11
        vsubsd      %xmm10, %xmm4,  %xmm12
        vaddsd      %xmm3,  %xmm12, %xmm12
        vsubsd      %xmm10, %xmm2,  %xmm13
        vaddsd      %xmm1,  %xmm13, %xmm13

        vmulsd      %xmm9,  %xmm11, %xmm11
        vmulsd      %xmm9,  %xmm12, %xmm12
        vmulsd      %xmm9,  %xmm13, %xmm13

        vaddsd      %xmm12, %xmm11, %xmm14
        vaddsd      %xmm13, %xmm14, %xmm14
        vaddsd      %xmm0,  %xmm14, %xmm14

        vmovsd      %xmm14, (%rsi,%rax,1)

        addq        $8,  %rsi
        decq        %rdi
        jnz         .Lt\@

.Ltskip\@:
        addq        %r14, %rdx
        decq        %r11
        jnz         .Lj\@

        addq        %r15, %rcx
        decq        %r10
        jnz         .Li\@
        .endm


        .text
        .globl  heat3d
        .type   heat3d,@function
heat3d:
        endbr

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = tsteps */
        movq    %rdx, %rbx              /* rbx = A */
        movq    %rcx, %rbp              /* rbp = B */
        leaq    -2(%rsi), %r13          /* r13 = cnt = n-2 */

        /* strides (64 bit, no truncation) */
        movq    %rsi, %r14
        shlq    $3,   %r14              /* r14 = ROW   = 8*n */
        movq    %r14, %r15
        imulq   %rsi, %r15              /* r15 = PLANE = 8*n*n */
        movq    %r14, %r8
        negq    %r8                     /* r8  = -ROW */
        movq    %r15, %r9
        negq    %r9                     /* r9  = -PLANE */

        /* broadcast the two constants (PIC-safe, plain .rodata) */
        vbroadcastsd .LC2(%rip),   %ymm8
        vbroadcastsd .LC125(%rip), %ymm9

        testq   %r12, %r12
        jle     .Ldone
        testq   %r13, %r13
        jle     .Ldone

        /* ------------------ time steps ------------------ */
.Lstep:
        sweep   %rbx, %rbp              /* A -> B */
        sweep   %rbp, %rbx              /* B -> A */

        decq    %r12
        jnz     .Lstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d


        .section        .rodata
        .align  8
.LC2:
        .double 2.0
.LC125:
        .double 0.125
