/* ---------------------------------------------------------------------
 *  heat3d(long tsteps, long n, double *A, double *B)
 *
 *  3-D explicit heat stencil, interior points 1 <= i,j,k <= n-2:
 *      B = A + 0.125*( (A(i+1)-2A(i)+A(i-1))
 *                    + (A(j+1)-2A(j)+A(j-1))
 *                    + (A(k+1)-2A(k)+A(k-1)) )
 *  then the same update from B back to A  (one "time step" = 2 passes),
 *  repeated tsteps times.  Only interior points are ever stored.
 *
 *  x86-64 / AVX (256-bit), System V calling convention.
 *
 *  registers:
 *    rdi  = remaining passes (2*tsteps)          r8  = srow   = 8n
 *    r10  = src base                             r9  = splane = 8n^2
 *    r11  = dst base                             rbp = dst row base
 *    r12  = src row base  (i,j)                  r13 = src row (i-1,j)
 *    r14  = src row (i+1,j)                      r15 = src row (i,j-1)
 *    rbx  = src row (i,j+1)                      rax = i counter
 *    rsi  = j counter                            rdx = k counters
 *    rcx  = byte offset from the row base (= 8*k)
 *    ymm15 = 0.125 in every lane
 * ------------------------------------------------------------------ */

/* vector body (4 doubles); rcx = 8*k offset */
        .macro  STENCIL_V
        vmovupd   (%r12,%rcx), %ymm0           /* Ac                    */
        vaddpd    %ymm0, %ymm0, %ymm1          /* twoA = Ac + Ac        */
        vmovupd   8(%r12,%rcx), %ymm2          /* A(i,j,k+1)            */
        vsubpd    %ymm1, %ymm2, %ymm2          /* A_{k+1} - twoA        */
        vmovupd  -8(%r12,%rcx), %ymm5          /* A(i,j,k-1)            */
        vaddpd    %ymm5, %ymm2, %ymm2          /* Dk                    */
        vmovupd   (%r14,%rcx), %ymm3           /* A(i+1,j,k)            */
        vsubpd    %ymm1, %ymm3, %ymm3
        vmovupd   (%r13,%rcx), %ymm5           /* A(i-1,j,k)            */
        vaddpd    %ymm5, %ymm3, %ymm3          /* Di                    */
        vmovupd   (%rbx,%rcx), %ymm4           /* A(i,j+1,k)            */
        vsubpd    %ymm1, %ymm4, %ymm4
        vmovupd   (%r15,%rcx), %ymm5           /* A(i,j-1,k)            */
        vaddpd    %ymm5, %ymm4, %ymm4          /* Dj                    */
        vaddpd    %ymm4, %ymm3, %ymm3          /* Di + Dj               */
        vaddpd    %ymm2, %ymm3, %ymm3          /* + Dk                  */
        vmulpd    %ymm15, %ymm3, %ymm3         /* 0.125 * sum           */
        vaddpd    %ymm0, %ymm3, %ymm3          /* Ac + 0.125*sum        */
        vmovupd   %ymm3, (%rbp,%rcx)           /* store                 */
        .endm

/* scalar body (used only for n = 3,4,5 where n-2 < 4) */
        .macro  STENCIL_S
        vmovsd    (%r12,%rcx), %xmm0
        vaddsd    %xmm0, %xmm0, %xmm1
        vmovsd    8(%r12,%rcx), %xmm2
        vsubsd    %xmm1, %xmm2, %xmm2
        vmovsd   -8(%r12,%rcx), %xmm5
        vaddsd    %xmm5, %xmm2, %xmm2
        vmovsd    (%r14,%rcx), %xmm3
        vsubsd    %xmm1, %xmm3, %xmm3
        vmovsd    (%r13,%rcx), %xmm5
        vaddsd    %xmm5, %xmm3, %xmm3
        vmovsd    (%rbx,%rcx), %xmm4
        vsubsd    %xmm1, %xmm4, %xmm4
        vmovsd    (%r15,%rcx), %xmm5
        vaddsd    %xmm5, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm3, %xmm3
        vaddsd    %xmm2, %xmm3, %xmm3
        vmulsd    %xmm15, %xmm3, %xmm3
        vaddsd    %xmm0, %xmm3, %xmm3
        vmovsd    %xmm3, (%rbp,%rcx)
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

        /* defensive: tsteps >= 1 and n >= 3 by contract */
        testq   %rdi, %rdi
        jle     .Lout
        cmpq    $3, %rsi
        jl      .Lout

        leaq    (%rdi,%rdi), %rdi              /* passes = 2*tsteps      */

        movq    %rdx, %r10                     /* src base = A           */
        movq    %rcx, %r11                     /* dst base = B           */

        movq    %rsi, %r8
        shlq    $3, %r8                        /* srow   = 8*n           */
        movq    %r8, %r9
        imulq   %rsi, %r9                      /* splane = 8*n*n         */

        vbroadcastsd .LC0(%rip), %ymm15        /* 0.125 everywhere       */

.Lpass:
        /* row pointers for (i=1, j=1) */
        leaq    (%r10,%r9), %r12
        addq    %r8, %r12                      /* src(i ,j )            */
        leaq    (%r11,%r9), %rbp
        addq    %r8, %rbp                      /* dst(i ,j )            */

        movq    %r12, %r13
        subq    %r9, %r13                      /* src(i-1,j)            */
        movq    %r12, %r14
        addq    %r9, %r14                      /* src(i+1,j)            */
        movq    %r12, %r15
        subq    %r8, %r15                      /* src(i,j-1)            */
        movq    %r12, %rbx
        addq    %r8, %rbx                      /* src(i,j+1)            */

        movq    %r8, %rax
        shrq    $3, %rax
        subq    $2, %rax                       /* i counter = n-2       */
.Li:
        movq    %r8, %rsi
        shrq    $3, %rsi
        subq    $2, %rsi                       /* j counter = n-2       */
.Lj:
        /* ---- k sweep for the current (i,j) row: k = 1 .. n-2 ----  */
        movq    %r8, %rdx
        subq    $16, %rdx
        shrq    $5, %rdx                       /* nchunks = (n-2) >> 2  */
        testq   %rdx, %rdx
        jz      .Lscal_row                     /* n-2 < 4  -> scalar    */

        movq    $8, %rcx                       /* offset of k = 1       */
.Lchunk:
        STENCIL_V
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lchunk

        /* remainder?  r = (n-2) & 3  */
        movq    %r8, %rdx
        shrq    $3, %rdx
        subq    $2, %rdx
        andq    $3, %rdx
        jz      .Lrowdone                      /* exact fit             */

        /* overlapping full vector: k = n-5 .. n-2 (all interior)     */
        movq    %r8, %rcx
        subq    $40, %rcx
        STENCIL_V
        jmp     .Lrowdone

.Lscal_row:
        movq    %r8, %rdx
        subq    $16, %rdx
        shrq    $3, %rdx                       /* count = n-2           */
        movq    $8, %rcx
.Lscal:
        STENCIL_S
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lscal

.Lrowdone:
        /* advance all row pointers to the next j (step srow) */
        addq    %r8, %r12
        addq    %r8, %r13
        addq    %r8, %r14
        addq    %r8, %r15
        addq    %r8, %rbx
        addq    %r8, %rbp
        decq    %rsi
        jnz     .Lj

        /* the j-walk stopped at j = n-1; jump to (i+1, j=1) = +2*srow */
        leaq    (%r12,%r8,2), %r12
        leaq    (%r13,%r8,2), %r13
        leaq    (%r14,%r8,2), %r14
        leaq    (%r15,%r8,2), %r15
        leaq    (%rbx,%r8,2), %rbx
        leaq    (%rbp,%r8,2), %rbp
        decq    %rax
        jnz     .Li

        xchgq   %r10, %r11                     /* swap src <-> dst      */
        decq    %rdi
        jnz     .Lpass

.Lout:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
