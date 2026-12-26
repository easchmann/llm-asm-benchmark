/* heat3d.S
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax).
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step is two stencil sweeps (A->B then B->A).  The sweep
 * body is written once; the source/destination base pointers are
 * swapped after every sweep.  All stores go through [p + rdx], where
 * rdx = dst - src (byte delta), so no separate destination pointer
 * register is needed.
 *
 * The arithmetic is evaluated in exactly the same order as the C
 * reference expression (no reassociation, no FMA), so the results
 * match a straightforward compilation of the C code bit-for-bit.
 *
 * Only SSE2/AVX-class (VEX) instructions are used.  No calls.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* ---- persistent state ---------------------------------- */
        mov     %rdx, %r13              /* r13 = src (starts as A) */
        mov     %rcx, %r14              /* r14 = dst (starts as B) */
        mov     %r14, %rdx
        sub     %r13, %rdx              /* rdx = dst - src (bytes) */

        lea     (%rdi,%rdi), %r15       /* r15 = 2*tsteps sweeps   */

        mov     %rsi, %rbx
        shl     $3, %rbx                /* rbx = 8*n    (j stride) */
        mov     %rsi, %rbp
        imul    %rsi, %rbp              /* rbp = n*n               */
        shl     $3, %rbp                /* rbp = 8*n*n  (i stride) */
        mov     %rbp, %r12
        neg     %r12                    /* r12 = -8*n*n            */
        mov     %rbx, %r11
        neg     %r11                    /* r11 = -8*n              */
        lea     -2(%rsi), %r10          /* r10 = m = n-2 (interior)*/

        vbroadcastsd .LC0125(%rip), %ymm7   /* ymm7 = {0.125,...} */

        test    %r15, %r15
        je      .Ldone                  /* tsteps == 0: nothing to do */
        test    %r10, %r10
        jle     .Ldone                  /* n < 3: no interior         */

        /* ---- one full sweep: dst[i][j][k] <- f(src) ------------- */
.Lsweep:
        lea     8(%r13,%rbx), %rsi      /* rsi = &src[1][1][1] ...   */
        add     %rbp, %rsi              /* ... + i-stride            */
        mov     %r10, %r8               /* i counter = n-2           */

.Li_loop:
        mov     %r10, %r9               /* j counter = n-2           */

.Lj_loop:
        mov     %rsi, %rax              /* p = &src[i][j][1]         */
        mov     %r10, %rcx              /* k counter = n-2           */

        /* vector part: 4 consecutive k per iteration */
.Lk_vec:
        cmp     $4, %rcx
        jl      .Lk_tail

        vmovupd (%rax), %ymm0           /* center C                  */
        vaddpd  %ymm0, %ymm0, %ymm6     /* 2*C                       */

        vmovupd (%rax,%rbp), %ymm1      /* A[i+1] - 2C + A[i-1]      */
        vsubpd  %ymm6, %ymm1, %ymm1
        vaddpd  (%rax,%r12), %ymm1, %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1     /* *0.125                    */
        vaddpd  %ymm0, %ymm1, %ymm1     /* C + term_i                */

        vmovupd (%rax,%rbx), %ymm2      /* A[j+1] - 2C + A[j-1]      */
        vsubpd  %ymm6, %ymm2, %ymm2
        vaddpd  (%rax,%r11), %ymm2, %ymm2
        vmulpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1     /* + term_j                  */

        vmovupd 8(%rax), %ymm3          /* A[k+1] - 2C + A[k-1]      */
        vsubpd  %ymm6, %ymm3, %ymm3
        vaddpd  -8(%rax), %ymm3, %ymm3
        vmulpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1     /* + term_k                  */

        vmovupd %ymm1, (%rax,%rdx)      /* dst[p] = result           */
        add     $32, %rax
        sub     $4, %rcx
        jmp     .Lk_vec

        /* scalar tail: 0..3 remaining k */
.Lk_tail:
        test    %rcx, %rcx
        jle     .Lrow_done

.Lk_scalar:
        vmovsd  (%rax), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm6

        vmovsd  (%rax,%rbp), %xmm1
        vsubsd  %xmm6, %xmm1, %xmm1
        vaddsd  (%rax,%r12), %xmm1, %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1

        vmovsd  (%rax,%rbx), %xmm2
        vsubsd  %xmm6, %xmm2, %xmm2
        vaddsd  (%rax,%r11), %xmm2, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        vmovsd  8(%rax), %xmm3
        vsubsd  %xmm6, %xmm3, %xmm3
        vaddsd  -8(%rax), %xmm3, %xmm3
        vmulsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1

        vmovsd  %xmm1, (%rax,%rdx)
        add     $8, %rax
        dec     %rcx
        jnz     .Lk_scalar

.Lrow_done:
        add     %rbx, %rsi              /* next j row                */
        dec     %r9
        jnz     .Lj_loop

        lea     (%rsi,%rbx,2), %rsi     /* skip 2 rows: next i plane */
        dec     %r8
        jnz     .Li_loop

        /* end of sweep: exchange src and dst, recompute delta */
        xchg    %r13, %r14
        mov     %r14, %rdx
        sub     %r13, %rdx
        dec     %r15
        jnz     .Lsweep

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

        .section .rodata
        .align 8
.LC0125:
        .quad   0x3FC0000000000000      /* 0.125 */

        .section .note.GNU-stack,"",@progbits
