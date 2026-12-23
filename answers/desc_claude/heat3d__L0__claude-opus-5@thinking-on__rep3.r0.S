/* heat3d: 3-D Jacobi-style heat stencil, AVX/AVX2 implementation
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Arithmetic is performed in exactly the same order as the reference C
 * code (no FMA contraction, no reassociation), so results are bit-exact.
 *
 * Register allocation (main loops):
 *   rax = k counter            rbx = i counter
 *   rcx = -si (= -8*n*n)      rdx = -sj (= -8*n)
 *   rsi = src pointer         rdi = dst pointer
 *   rbp = j counter           r8  = i_delta = si - m*sj
 *   r9  = sj = 8*n            r10 = si = 8*n*n
 *   r11 = m = n-2             r12 = src base    r13 = dst base
 *   r14 = remaining passes    r15 = j_delta = sj - 8*m
 *   ymm15 = 0.125 (broadcast)
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* ---- vector block: 4 doubles, byte offset \off from rsi/rdi ---- */
.macro  VBLK off, rc, rt, r1, r2, r3
        vmovupd \off(%rsi), \rc                 /* c            */
        vaddpd  \rc, \rc, \rt                   /* t = 2*c      */
        vmovupd \off(%rsi,%r10,1), \r1          /* A(i+1,j,k)   */
        vsubpd  \rt, \r1, \r1
        vaddpd  \off(%rsi,%rcx,1), \r1, \r1     /* + A(i-1,j,k) */
        vmulpd  %ymm15, \r1, \r1                /* term1        */
        vmovupd \off(%rsi,%r9,1), \r2           /* A(i,j+1,k)   */
        vsubpd  \rt, \r2, \r2
        vaddpd  \off(%rsi,%rdx,1), \r2, \r2     /* + A(i,j-1,k) */
        vmulpd  %ymm15, \r2, \r2                /* term2        */
        vmovupd \off+8(%rsi), \r3               /* A(i,j,k+1)   */
        vsubpd  \rt, \r3, \r3
        vaddpd  \off-8(%rsi), \r3, \r3          /* + A(i,j,k-1) */
        vmulpd  %ymm15, \r3, \r3                /* term3        */
        vaddpd  \r2, \r1, \r1                   /* t1+t2        */
        vaddpd  \r3, \r1, \r1                   /* +t3          */
        vaddpd  \rc, \r1, \r1                   /* +c           */
        vmovupd \r1, \off(%rdi)
.endm

/* ---- scalar block: 1 double ---- */
.macro  SBLK
        vmovsd  (%rsi), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%rsi,%r10,1), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rsi,%rcx,1), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%rsi,%r9,1), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rsi,%rdx,1), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vmovsd  8(%rsi), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rsi), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
.endm

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        cmp     $3, %rsi                /* n >= 3 ? */
        jl      .Ldone
        test    %rdi, %rdi              /* tsteps >= 1 ? */
        jle     .Ldone

        mov     %rdi, %r14
        add     %r14, %r14              /* passes = 2*tsteps */

        mov     %rsi, %r11
        sub     $2, %r11                /* m = n-2 */

        mov     %rsi, %r9
        shl     $3, %r9                 /* sj = 8*n */

        mov     %rsi, %r10
        imul    %rsi, %r10
        shl     $3, %r10                /* si = 8*n*n */

        mov     %rdx, %r12              /* src = A */
        mov     %rcx, %r13              /* dst = B */

        mov     %r11, %r15
        shl     $3, %r15
        neg     %r15
        add     %r9, %r15               /* j_delta = sj - 8*m */

        mov     %r11, %rax
        imul    %r9, %rax
        mov     %r10, %r8
        sub     %rax, %r8               /* i_delta = si - m*sj */

        mov     %r10, %rcx
        neg     %rcx                    /* -si */
        mov     %r9, %rdx
        neg     %rdx                    /* -sj */

        movabs  $0x3FC0000000000000, %rax       /* 0.125 */
        vmovq   %rax, %xmm15
        vbroadcastsd %xmm15, %ymm15

/* =============================== pass loop =============================== */
.Lpass:
        lea     (%r12,%r10,1), %rsi
        add     %r9, %rsi
        add     $8, %rsi                /* &src(1,1,1) */
        lea     (%r13,%r10,1), %rdi
        add     %r9, %rdi
        add     $8, %rdi                /* &dst(1,1,1) */

        mov     %r11, %rbx              /* i = m */
.Li_loop:
        mov     %r11, %rbp              /* j = m */
.Lj_loop:
        mov     %r11, %rax              /* k count = m */

        cmp     $8, %rax
        jl      .Lv4chk
.Lv8:
        VBLK    0,  %ymm0, %ymm1, %ymm2, %ymm3, %ymm4
        VBLK    32, %ymm5, %ymm6, %ymm7, %ymm8, %ymm9
        add     $64, %rsi
        add     $64, %rdi
        sub     $8, %rax
        cmp     $8, %rax
        jge     .Lv8

.Lv4chk:
        cmp     $4, %rax
        jl      .Ltail
        VBLK    0,  %ymm0, %ymm1, %ymm2, %ymm3, %ymm4
        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %rax

.Ltail:
        test    %rax, %rax
        jz      .Lk_done
.Lsc:
        SBLK
        add     $8, %rsi
        add     $8, %rdi
        dec     %rax
        jnz     .Lsc

.Lk_done:
        add     %r15, %rsi              /* advance to next j row */
        add     %r15, %rdi
        dec     %rbp
        jnz     .Lj_loop

        add     %r8, %rsi               /* advance to next i plane */
        add     %r8, %rdi
        dec     %rbx
        jnz     .Li_loop

        xchg    %r12, %r13              /* swap src / dst */
        dec     %r14
        jnz     .Lpass

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d
        .section        .note.GNU-stack,"",@progbits
