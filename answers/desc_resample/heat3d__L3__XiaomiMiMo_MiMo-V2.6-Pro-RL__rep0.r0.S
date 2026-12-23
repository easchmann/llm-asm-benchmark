/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Element (i,j,k) of an n x n x n array lies at byte offset 8*(i*n*n + j*n + k).
 *
 * Per time step:
 *      B(i,j,k) = A(i,j,k) + 0.125*( (A(i,j,k-1) - 2*A(i,j,k) + A(i,j,k+1))
 *                                  + (A(i,j-1,k) - 2*A(i,j,k) + A(i,j+1,k))
 *                                  + (A(i-1,j,k) - 2*A(i,j,k) + A(i+1,j,k)) )
 * for 1 <= i,j,k <= n-2, and then the same stencil from B back into A.
 *
 * The inner (k) direction is handled with 4-wide AVX packed doubles, with a
 * scalar tail.  Registers held throughout the sweeps:
 *      %rbp = n          %rsi = 8*n          %rbx = 8*n*n
 *      %r12 = A          %r13 = B            (%rsp) = tsteps counter
 *      %r14 = byte offset of element (i,j,0)
 * The innermost kernel needs one running pointer per affected plane plus the
 * destination pointer and a loop counter:
 *      %rax = (i ,j ,k)     %r8 = (i ,j-1,k)   %r10 = (i-1,j ,k)
 *      %rcx = destination   %r9 = (i ,j+1,k)   %r11 = (i+1,j ,k)
 * with the k-1 / k+1 neighbour lines addressed by the +-8 byte displacement
 * of the centre pointer.
 */

        .macro  SWEEP   src, dst
        /* r14 = 8*(i*n*n + j*n), start at the first interior point (1,1,0) */
        leaq    (%rbx,%rsi), %r14
        leaq    -2(%rbp), %r15              /* i loop count = n-2 */

.Lsw_i\@:
        leaq    -2(%rbp), %rdi              /* j loop count = n-2 */

.Lsw_j\@:
        leaq    8(%\src,%r14), %rax         /* k = 1 of centre line       */
        leaq    8(%\dst,%r14), %rcx         /* k = 1 of destination line  */
        movq    %rax, %r8
        subq    %rsi, %r8                   /* line j-1                   */
        leaq    (%rax,%rsi), %r9            /* line j+1                   */
        movq    %rax, %r10
        subq    %rbx, %r10                  /* line i-1                   */
        leaq    (%rax,%rbx), %r11           /* line i+1                   */

        leaq    -2(%rbp), %rdx              /* k loop count = n-2         */

        /* ---- 4 points at a time ------------------------------------ */
.Lsw_vec\@:
        cmpq    $4, %rdx
        jb      .Lsw_tail\@

        vmovupd (%rax), %ymm0               /* c   = A(i,j,k..k+3)        */
        vmulpd  %ymm15, %ymm0, %ymm7        /* t   = 2*c                  */
        vmovupd -8(%rax), %ymm1             /* A(i,j,k-1..k+2)            */
        vmovupd 8(%rax), %ymm2              /* A(i,j,k+1..k+4)            */
        vsubpd  %ymm7, %ymm1, %ymm1         /* km - 2c                    */
        vaddpd  %ymm2, %ymm1, %ymm1         /* + kp   ->  d_z             */
        vmovupd (%r8), %ymm3                /* A(i,j-1,k..)               */
        vmovupd (%r9), %ymm4                /* A(i,j+1,k..)               */
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3         /* d_y                        */
        vmovupd (%r10), %ymm5               /* A(i-1,j,k..)               */
        vmovupd (%r11), %ymm6               /* A(i+1,j,k..)               */
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5         /* d_x                        */
        vaddpd  %ymm3, %ymm1, %ymm1         /* d_z + d_y                  */
        vaddpd  %ymm5, %ymm1, %ymm1         /* + d_x                      */
        vmulpd  %ymm14, %ymm1, %ymm1        /* 0.125 * sum                */
        vaddpd  %ymm1, %ymm0, %ymm0         /* c + 0.125*sum              */
        vmovupd %ymm0, (%rcx)

        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rdx
        jmp     .Lsw_vec\@

        /* ---- remaining 0..3 points --------------------------------- */
.Lsw_tail\@:
        testq   %rdx, %rdx
        jz      .Lsw_row\@

.Lsw_scal\@:
        vmovsd  (%rax), %xmm0               /* centre                     */
        vmulsd  %xmm15, %xmm0, %xmm7        /* 2 * centre                 */
        vmovsd  -8(%rax), %xmm1
        vmovsd  8(%rax), %xmm2
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1         /* d_z                        */
        vmovsd  (%r8), %xmm3
        vmovsd  (%r9), %xmm4
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3         /* d_y                        */
        vmovsd  (%r10), %xmm5
        vmovsd  (%r11), %xmm6
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5         /* d_x                        */
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1        /* 0.125 * sum                */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)

        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     .Lsw_scal\@

        /* ---- next row / next plane --------------------------------- */
.Lsw_row\@:
        addq    %rsi, %r14                  /* next j : + 8*n             */
        decq    %rdi
        jnz     .Lsw_j\@

        leaq    (%r14,%rsi,2), %r14         /* next i : + 8*n*n (see text)*/
        decq    %r15
        jnz     .Lsw_i\@
        .endm


        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                    /* keep 16 byte alignment     */

        vbroadcastsd .Lc_125(%rip), %ymm14  /* 0.125                      */
        vbroadcastsd .Lc_2(%rip), %ymm15    /* 2.0                        */

        movq    %rdi, (%rsp)                /* tsteps counter             */
        movq    %rsi, %rbp                  /* n                          */
        movq    %rdx, %r12                  /* A                          */
        movq    %rcx, %r13                  /* B                          */

        shlq    $3, %rsi                    /* 8*n   -> %rsi              */
        movq    %rbp, %rbx
        imulq   %rbp, %rbx                  /* n*n                        */
        shlq    $3, %rbx                    /* 8*n*n -> %rbx              */

.Ltsteps:
        SWEEP   r12, r13                    /* A -> B                     */
        SWEEP   r13, r12                    /* B -> A                     */
        decq    (%rsp)
        jnz     .Ltsteps

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.Lc_125:
        .double 0.125
.Lc_2:
        .double 2.0

        .section .note.GNU-stack,"",@progbits
