/*
 * jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each timestep performs two complete, independent sweeps:
 *   Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1 .. n-2
 *   Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1 .. n-2
 * Indices 0 and n-1 of both arrays are read (as stencil taps) but never
 * stored, so the boundary values are preserved.
 *
 * Within a sweep the source and destination are distinct non-overlapping
 * arrays, so each sweep vectorizes with three sliding 32-byte unaligned
 * windows (4 doubles per iteration) plus a scalar tail of (n-2)&3 elements.
 * Lanes accumulate (left + mid) + right -- the same association order as
 * the scalar code -- and divide by broadcast 3.0, so vector and scalar
 * results are bit-identical to the straight C reference.
 *
 * Only caller-saved registers are used (rax, r8-r11; the incoming
 * argument registers; xmm0-xmm2, xmm5/ymm5).  There is no stack frame,
 * no pushes/pops, and this is a pure leaf function.
 *
 * Register roles:
 *   rdi : remaining timesteps (pre-tested, decremented once per iteration)
 *   rsi : n (setup only)
 *   rdx : base of A (fixed)
 *   rcx : base of B (fixed)
 *   rax : element index i within the current sweep
 *   r11 : constant vector trip count  v = (n-2) >> 2
 *   r8  : constant scalar tail count  s = (n-2) & 3
 *   r9  : live vector counter (reloaded from r11 every sweep)
 *   r10 : live tail counter   (reloaded from r8  every sweep)
 *   ymm5/xmm5 : constant 3.0 broadcast to all lanes (0x4008000000000000)
 */

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function

/*
 * One full stencil sweep from \src to \dst over i = 1 .. n-2.
 * Expands inline (a macro, not a call).  Uses rax, r9, r10, xmm0-xmm2/ymm0-ymm2.
 * Guarantees:
 *   vector iteration k handles i = 4k+1 .. 4k+4; the last store index is
 *   4v <= n-2 and the highest load index is 4v+1 <= n-1;
 *   the tail handles i = 4v+1 .. n-2 with 8-byte accesses.
 * So every access stays within elements 0 .. n-1 and stores never touch
 * the boundary elements.
 */
.macro SWEEP src, dst
    movl    $1, %eax                    /* i = 1                         */
    movq    %r11, %r9                   /* vector trips v = (n-2) >> 2   */
    testq   %r9, %r9
    jz      1f
    .p2align 4
0:                                      /* --- vector body, 4 doubles -- */
    vmovupd -8(\src,%rax,8), %ymm0      /* left  : src[i-1 .. i+2]       */
    vmovupd  (\src,%rax,8), %ymm1       /* mid   : src[i   .. i+3]       */
    vmovupd  8(\src,%rax,8), %ymm2      /* right : src[i+1 .. i+4]       */
    vaddpd  %ymm1, %ymm0, %ymm0         /* left + mid                    */
    vaddpd  %ymm2, %ymm0, %ymm0         /* (left + mid) + right          */
    vdivpd  %ymm5, %ymm0, %ymm0         /* / 3.0                         */
    vmovupd %ymm0, (\dst,%rax,8)        /* dst[i .. i+3]                 */
    addq    $4, %rax                    /* i += 4                        */
    decq    %r9
    jnz     0b
1:                                      /* --- scalar tail, (n-2)&3 ---- */
    movq    %r8, %r10
    testq   %r10, %r10
    jz      3f
2:
    vmovsd  -8(\src,%rax,8), %xmm0      /* left                          */
    vaddsd  (\src,%rax,8), %xmm0, %xmm0 /* left + mid                    */
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0/* (left + mid) + right          */
    vdivsd  %xmm5, %xmm0, %xmm0         /* / 3.0                         */
    vmovsd  %xmm0, (\dst,%rax,8)
    incq    %rax                        /* i += 1                        */
    decq    %r10
    jnz     2b
3:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone                      /* tsteps <= 0: nothing to do    */
    leaq    -2(%rsi), %rax              /* m = n - 2 (interior count)    */
    testq   %rax, %rax
    jle     .Ldone                      /* n <= 2: no interior points    */
    movq    %rax, %r11
    shrq    $2, %r11                    /* r11 = v = (n-2) >> 2          */
    andl    $3, %eax
    movl    %eax, %r8d                  /* r8  = s = (n-2) & 3           */

    movabsq $0x4008000000000000, %rax   /* bit pattern of 3.0            */
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5           /* ymm5 = {3.0, 3.0, 3.0, 3.0}   */

.Louter:                                /* one timestep per iteration    */
    SWEEP   %rdx, %rcx                  /* B <- stencil(A)               */
    SWEEP   %rcx, %rdx                  /* A <- stencil(B)               */
    decq    %rdi
    jnz     .Louter

.Ldone:
    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
