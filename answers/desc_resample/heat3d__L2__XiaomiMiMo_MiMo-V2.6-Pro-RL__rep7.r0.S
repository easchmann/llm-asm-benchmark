/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, AT&T syntax, AVX2 allowed but no AVX-512.
 *
 * Element (i,j,k) lives at byte offset 8*((i*n + j)*n + k) = i*PB + j*RB + 8k
 * with   RB = 8n (row stride),  PB = 8n*n (plane stride).
 *
 * Each time step is exactly two interior sweeps:
 *      B <- f(A) then A <- f(B)
 * so the whole function is 2*tsteps alternating sweeps, handled with one
 * sweep body that swaps the roles of the two arrays after every pass.
 *
 * Register map used inside the function:
 *   %rbx  number of sweeps still to run (2*tsteps)
 *   %r8   base of the current source array
 *   %r10  dst - src   (constant within one sweep; dst = src + %r10)
 *   %r12  +RB   %r13 -RB   %r14 +PB   %r15 -PB
 *   %r11  n-2   (number of interior planes / rows / columns per dimension)
 *   %rsi  current source plane pointer        %rdi  plane loop counter
 *   %rbp  current source row pointer          %rcx  row loop loop counter
 *   %rax  pointer to src(i,j,k) of current vector chunk
 *   %rdx  number of interior k left on this row
 */

        .text

        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        cmpq    $1, %rdi                /* tsteps >= 1 */
        jl      .Lret
        cmpq    $3, %rsi                /* n >= 3 */
        jl      .Lret

        leaq    (%rdi,%rdi), %rbx       /* 2 sweeps per time step */
        movq    %rdx, %r8               /* source base = A */
        movq    %rcx, %r10
        subq    %rdx, %r10              /* destination offset = B - A */

        leaq    0(,%rsi,8), %r12        /* %r12 = +8n   (row byte stride)   */
        movq    %r12, %r13
        negq    %r13                    /* %r13 = -8n                      */
        movq    %r12, %r14
        imulq   %rsi, %r14              /* %r14 = +8n*n (plane byte stride)*/
        movq    %r14, %r15
        negq    %r15                    /* %r15 = -8n*n                    */
        leaq    -2(%rsi), %r11          /* %r11 = n-2                      */

/* ------------------------------------------------------------------ */
/* one full sweep: write interior of (src + dst offset) from src       */
/* ------------------------------------------------------------------ */
.Lsweep:
        leaq    (%r8,%r14), %rsi        /* plane i = 1 */
        movq    %r11, %rdi              /* planes left = n-2 */

.Lplane:
        leaq    (%rsi,%r12), %rbp       /* row j = 1 */
        movq    %r11, %rcx              /* rows left = n-2 */

.Lrow:
        leaq    8(%rbp), %rax           /* &src(i,j,1) */
        movq    %r11, %rdx              /* interior columns = n-2 */

/* --- vector part: 4 interior columns per iteration ---------------- */
.Lkvec:
        cmpq    $4, %rdx
        jb      .Lkvec_end

        vmovupd         (%rax),        %ymm0   /* a        */
        vmovupd         (%rax,%r13,1), %ymm1   /* i,j-1,k  */
        vmovupd         (%rax,%r12,1), %ymm2   /* i,j+1,k  */
        vmovupd         (%rax,%r15,1), %ymm3   /* i-1,j,k  */
        vmovupd         (%rax,%r14,1), %ymm4   /* i+1,j,k  */
        vmovupd        -8(%rax),       %ymm5   /* k-1      */
        vmovupd         8(%rax),       %ymm6   /* k+1      */

        vaddpd  %ymm0,  %ymm0,  %ymm7         /* 2a               */
        vsubpd  %ymm7,  %ymm4,  %ymm8         /* ip - 2a          */
        vaddpd  %ymm3,  %ymm8,  %ymm8         /* + im  -> Di      */
        vsubpd  %ymm7,  %ymm2,  %ymm9         /* jp - 2a          */
        vaddpd  %ymm1,  %ymm9,  %ymm9         /* + jm  -> Dj      */
        vsubpd  %ymm7,  %ymm6,  %ymm10        /* kp - 2a          */
        vaddpd  %ymm5,  %ymm10, %ymm10        /* + km  -> Dk      */
        vaddpd  %ymm9,  %ymm8,  %ymm8         /* Di + Dj          */
        vaddpd  %ymm10, %ymm8,  %ymm8         /* + Dk             */
        vmulpd  .LC0(%rip), %ymm8, %ymm8      /* * 0.125          */
        vaddpd  %ymm0,  %ymm8,  %ymm8         /* + a              */
        vmovupd %ymm8, (%rax,%r10,1)          /* store interior   */

        addq    $32, %rax
        subq    $4, %rdx
        jmp     .Lkvec

/* --- scalar tail: 0..3 remaining interior columns ----------------- */
.Lkvec_end:
        testq   %rdx, %rdx
        je      .Lrow_end

.Lkscal:
        vmovsd          (%rax),        %xmm0   /* a        */
        vmovsd          (%rax,%r13,1), %xmm1   /* i,j-1,k  */
        vmovsd          (%rax,%r12,1), %xmm2   /* i,j+1,k  */
        vmovsd          (%rax,%r15,1), %xmm3   /* i-1,j,k  */
        vmovsd          (%rax,%r14,1), %xmm4   /* i+1,j,k  */
        vmovsd         -8(%rax),       %xmm5   /* k-1      */
        vmovsd          8(%rax),       %xmm6   /* k+1      */

        vaddsd  %xmm0,  %xmm0,  %xmm7
        vsubsd  %xmm7,  %xmm4,  %xmm8
        vaddsd  %xmm3,  %xmm8,  %xmm8         /* Di */
        vsubsd  %xmm7,  %xmm2,  %xmm9
        vaddsd  %xmm1,  %xmm9,  %xmm9         /* Dj */
        vsubsd  %xmm7,  %xmm6,  %xmm10
        vaddsd  %xmm5,  %xmm10, %xmm10        /* Dk */
        vaddsd  %xmm9,  %xmm8,  %xmm8
        vaddsd  %xmm10, %xmm8,  %xmm8
        vmulsd  .LC0(%rip), %xmm8, %xmm8
        vaddsd  %xmm0,  %xmm8,  %xmm8
        vmovsd  %xmm8, (%rax,%r10,1)

        addq    $8, %rax
        decq    %rdx
        jne     .Lkscal

/* --- next row / next plane ---------------------------------------- */
.Lrow_end:
        addq    %r12, %rbp              /* next row:  j+1 */
        decq    %rcx
        jne     .Lrow

        addq    %r14, %rsi              /* next plane: i+1 */
        decq    %rdi
        jne     .Lplane

        addq    %r10, %r8               /* source becomes the old dest */
        negq    %r10                    /* swap roles of the two arrays*/
        decq    %rbx
        jne     .Lsweep

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.LC0:
        .double 0.125, 0.125, 0.125, 0.125
