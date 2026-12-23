/* ------------------------------------------------------------------
   jacobi2d(long tsteps, long n, double *A, double *B)
   ------------------------------------------------------------------
   System V AMD64 ABI, GNU as, AT&T syntax.

   Memory layout: A and B are n x n, row-major, element (i,j) at i*n+j.
   Both matrices are input and output; only the interior 1 <= i,j <= n-2
   is written, the border rows/columns are never stored to.

   Each time step:
        B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
        A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
   for 1 <= i,j <= n-2.

   The second update reads B[i][j+1] and B[i+1][j], i.e. interior values
   produced by the first update, so the sweeps cannot be fused per element:
   the whole interior of B is computed first, then the whole interior of A.
   Each sweep reads one array and writes the other (A and B never overlap),
   therefore accesses inside one sweep are independent of each other.

   Kernel: AVX, 256-bit, 4 doubles per instruction (vmovupd/vaddpd/vmulpd),
   vbroadcastsd of 0.2 from .rodata, no FMA (so results match plain scalar
   double arithmetic lane by lane), unaligned loads/stores. The remaining
   (n-2) & 3 columns per row are handled by a scalar SSE2 tail.

   Register allocation (persistent):  %rbx = tsteps, %r12 = A base,
   %r13 = B base, %r14 = row stride 8*n bytes, %r15 = n-2,
   %r11 = (n-2)>>2 (vector chunks per row),
   %ymm15 = broadcast 0.2 (lane 0 reused through %xmm15).
   ------------------------------------------------------------------ */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 5
jacobi2d:
        /* ---- callee-saved registers ---- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- guards (defensive: spec guarantees tsteps >= 1, n >= 3) ---- */
        testq   %rdi, %rdi                  /* tsteps <= 0 ?             */
        jle     .Lexit
        cmpq    $3, %rsi                    /* n < 3 -> no interior      */
        jl      .Lexit

        /* ---- persistent setup ---- */
        movq    %rdi, %rbx                  /* tsteps                    */
        movq    %rdx, %r12                  /* A base                    */
        movq    %rcx, %r13                  /* B base                    */
        movq    %rsi, %r14
        shlq    $3, %r14                    /* S = 8*n bytes             */
        leaq    -2(%rsi), %r15              /* m = n-2 (interior size)   */
        movq    %r15, %r11
        shrq    $2, %r11                    /* vec_cnt = (n-2) >> 2      */

        vbroadcastsd .LC0(%rip), %ymm15     /* 0.2                       */

/* ================== time steps ================== */
.Ltime:

        /* ---------- sweep 1: source = A (%r12), destination = B (%r13) ---------- */
        movq    %r12, %rdi                  /* p_up  = A + 0*S  (row i-1) */
        leaq    (%r12,%r14), %rsi           /* p_cur = A + 1*S  (row i  ) */
        leaq    (%r12,%r14,2), %rdx         /* p_dn  = A + 2*S  (row i+1) */
        leaq    (%r13,%r14), %rcx           /* p_dst = B + 1*S  (row i  ) */
        movq    %r15, %r10                  /* row counter = n-2          */

.Lrow1:
        movq    $8, %r8                     /* byte offset of column 1    */
        movq    %r11, %r9                   /* vector chunks              */
        testq   %r9, %r9
        jz      .Lvec1_done
.Lvec1:                                       /* 4 columns at once          */
        vmovupd (%rsi,%r8), %ymm1           /* A[i  ][j .. j+3]           */
        vmovupd -8(%rsi,%r8), %ymm2         /* A[i  ][j-1 .. j+2]         */
        vmovupd  8(%rsi,%r8), %ymm3         /* A[i  ][j+1 .. j+4]         */
        vmovupd (%rdi,%r8), %ymm4           /* A[i-1][j .. j+3]           */
        vmovupd (%rdx,%r8), %ymm5           /* A[i+1][j .. j+3]           */
        vaddpd  %ymm2, %ymm1, %ymm1         /* cen + lef                  */
        vaddpd  %ymm3, %ymm1, %ymm1         /* + rig                      */
        vaddpd  %ymm5, %ymm1, %ymm1         /* + dn                       */
        vaddpd  %ymm4, %ymm1, %ymm1         /* + up                       */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%r8)           /* B[i][j .. j+3]             */
        addq    $32, %r8
        decq    %r9
        jnz     .Lvec1

.Lvec1_done:
        movq    %r15, %rax
        andq    $3, %rax                    /* sca_cnt = (n-2) & 3        */
        testq   %rax, %rax
        jz      .Lrow1_end
.Lsca1:                                       /* scalar tail, one column    */
        vmovsd  (%rsi,%r8), %xmm1           /* A[i  ][j  ]                */
        vmovsd  -8(%rsi,%r8), %xmm2         /* A[i  ][j-1]                */
        vmovsd   8(%rsi,%r8), %xmm3         /* A[i  ][j+1]                */
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rdx,%r8), %xmm1, %xmm1    /* A[i+1][j]                  */
        vaddsd  (%rdi,%r8), %xmm1, %xmm1    /* A[i-1][j]                  */
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%r8)           /* B[i][j]                    */
        addq    $8, %r8
        decq    %rax
        jnz     .Lsca1

.Lrow1_end:
        addq    %r14, %rdi                  /* advance to next row        */
        addq    %r14, %rsi
        addq    %r14, %rdx
        addq    %r14, %rcx
        decq    %r10
        jnz     .Lrow1

        /* ---------- sweep 2: source = B (%r13), destination = A (%r12) ---------- */
        movq    %r13, %rdi
        leaq    (%r13,%r14), %rsi
        leaq    (%r13,%r14,2), %rdx
        leaq    (%r12,%r14), %rcx
        movq    %r15, %r10

.Lrow2:
        movq    $8, %r8
        movq    %r11, %r9
        testq   %r9, %r9
        jz      .Lvec2_done
.Lvec2:
        vmovupd (%rsi,%r8), %ymm1           /* B[i  ][j .. j+3]           */
        vmovupd -8(%rsi,%r8), %ymm2         /* B[i  ][j-1 .. j+2]         */
        vmovupd  8(%rsi,%r8), %ymm3         /* B[i  ][j+1 .. j+4]         */
        vmovupd (%rdi,%r8), %ymm4           /* B[i-1][j .. j+3]           */
        vmovupd (%rdx,%r8), %ymm5           /* B[i+1][j .. j+3]           */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%r8)           /* A[i][j .. j+3]             */
        addq    $32, %r8
        decq    %r9
        jnz     .Lvec2

.Lvec2_done:
        movq    %r15, %rax
        andq    $3, %rax
        testq   %rax, %rax
        jz      .Lrow2_end
.Lsca2:
        vmovsd  (%rsi,%r8), %xmm1
        vmovsd  -8(%rsi,%r8), %xmm2
        vmovsd   8(%rsi,%r8), %xmm3
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rdx,%r8), %xmm1, %xmm1    /* B[i+1][j]                  */
        vaddsd  (%rdi,%r8), %xmm1, %xmm1    /* B[i-1][j]                  */
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%r8)           /* A[i][j]                    */
        addq    $8, %r8
        decq    %rax
        jnz     .Lsca2

.Lrow2_end:
        addq    %r14, %rdi
        addq    %r14, %rsi
        addq    %r14, %rdx
        addq    %r14, %rcx
        decq    %r10
        jnz     .Lrow2

        /* ---------- next time step ---------- */
        decq    %rbx
        jnz     .Ltime

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section    .rodata
        .p2align 3
.LC0:
        .double 0.2

        .section    .note.GNU-stack,"",@progbits
