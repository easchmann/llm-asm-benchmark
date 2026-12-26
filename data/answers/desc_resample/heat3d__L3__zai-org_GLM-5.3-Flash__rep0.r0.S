# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3-D Jacobi stencil:  dst = 0.25*a + 0.125*(sum of the 6 axis neighbours)
# (algebraically identical to a + 0.125*(second difference along x,y,z)).
# One "tstep" = B <- stencil(A), then A <- stencil(B).
#
# Vectorized along the fastest axis k (contiguous), 4 doubles per AVX
# register; remainder handled scalar.  Boundary planes/rows/elements of
# both arrays are never written.
#
# Register usage (persistent):
#   rsi = n            rbx = jstep = 8n          rbp = istep = 8*n*n
#   r10 = -jstep       r11 = -istep
#   r13 = current src array, r14 = current dst array (swapped per sweep)
#   r15 = remaining sweeps (counts down from 2*tsteps)
#   ymm15 = 0.125, ymm14 = 0.25
# Temporary: rax, rcx, rdx, rdi, r8, r9, r12
# ---------------------------------------------------------------------------
        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* rsi = n (unchanged throughout) */
        mov     %rsi, %rbx
        shl     $3, %rbx                /* rbx = jstep = 8n                */
        mov     %rsi, %rax
        imul    %rsi, %rax
        shl     $3, %rax
        mov     %rax, %rbp              /* rbp = istep = 8*n*n             */
        mov     %rbx, %r10
        neg     %r10                    /* r10 = -jstep                    */
        mov     %rbp, %r11
        neg     %r11                    /* r11 = -istep                    */
        lea     (%rdi,%rdi), %r15       /* r15 = 2*tsteps sweeps           */
        mov     %rdx, %r13              /* r13 = src array (A first)       */
        mov     %rcx, %r14              /* r14 = dst array (B first)       */

        movabs  $0x3fc0000000000000, %rax   /* double 0.125 */
        movq    %rax, %xmm15
        vbroadcastsd %xmm15, %ymm15
        movabs  $0x3fd0000000000000, %rax   /* double 0.25  */
        movq    %rax, %xmm14
        vbroadcastsd %xmm14, %ymm14

.Lsweep:
        /* ---- r12 = src + (n-1)*istep : plane-loop end sentinel ---- */
        mov     %rsi, %rdi
        imul    %rbp, %rdi
        sub     %rbp, %rdi
        add     %r13, %rdi
        mov     %rdi, %r12

        /* rcx = planebase(i=1) + (n-2)*jstep = src + 2*istep - 2*jstep
           (j-row end sentinel) */
        lea     (%rbp,%rbp), %rcx
        sub     %rbx, %rcx
        sub     %rbx, %rcx
        add     %r13, %rcx

        /* r9/r8 = src/dst plane i=1 base (pre-positioned at row j=0) */
        lea     (%r13,%rbp), %r9
        lea     (%r14,%rbp), %r8

.Ljrow:
        add     %rbx, %r9               /* advance to row j (j = 1..n-2) */
        add     %rbx, %r8

        /* ---- vectorized k loop: full groups of 4 interior points ---- */
        mov     %rsi, %rdi
        sub     $2, %rdi
        shr     $2, %rdi                /* number of full 4-wide groups */
        test    %rdi, %rdi
        jz      .Ltail
        lea     8(%r9), %rax            /* src element pointer, k = 1 */
        lea     8(%r8), %rdx            /* dst element pointer, k = 1 */
.Lkvec:
        vmovupd (%rax), %ymm0           /* a                                    */
        vmovupd -8(%rax), %ymm1         /* a(i,j,k-1)                           */
        vmovupd 8(%rax), %ymm2          /* a(i,j,k+1)                           */
        vmovupd (%rax,%r10), %ymm3      /* a(i,j-1,k)                           */
        vmovupd (%rax,%rbx), %ymm4      /* a(i,j+1,k)                           */
        vmovupd (%rax,%r11), %ymm5      /* a(i-1,j,k)                           */
        vmovupd (%rax,%rbp), %ymm6      /* a(i+1,j,k)                           */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1     /* sum of six neighbours                */
        vmulpd  %ymm15, %ymm1, %ymm1    /* 0.125 * sum                          */
        vmulpd  %ymm14, %ymm0, %ymm0    /* 0.25 * a                             */
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        add     $32, %rax
        add     $32, %rdx
        dec     %rdi
        jnz     .Lkvec

        /* ---- scalar remainder: (n-2) & 3 leftover points ---- */
.Ltail:
        mov     %rsi, %rdi
        sub     $2, %rdi
        and     $3, %rdi
        jz      .Lrowdone
.Lksc:
        vmovsd  (%rax), %xmm0
        vmovsd  -8(%rax), %xmm1
        vmovsd  8(%rax), %xmm2
        vmovsd  (%rax,%r10), %xmm3
        vmovsd  (%rax,%rbx), %xmm4
        vmovsd  (%rax,%r11), %xmm5
        vmovsd  (%rax,%rbp), %xmm6
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmulsd  %xmm14, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        add     $8, %rax
        add     $8, %rdx
        dec     %rdi
        jnz     .Lksc

.Lrowdone:
        cmp     %rcx, %r9               /* more interior rows in plane? */
        jb      .Ljrow

        /* advance to next plane's row j=0 pointer (needs +2*jstep) */
        add     %rbx, %r9
        add     %rbx, %r8
        add     %rbx, %r9
        add     %rbx, %r8
        add     %rbp, %rcx              /* j-row sentinel of next plane */
        cmp     %r12, %r9               /* more interior planes? */
        jb      .Ljrow

        /* ---- sweep finished: swap src/dst roles for next sweep ---- */
        xchg    %r13, %r14
        dec     %r15
        jnz     .Lsweep

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d
