/* ------------------------------------------------------------------
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  x86-64 System V AMD64 ABI, GNU as (AT&T syntax).
 *  SSE2 / AVX / AVX2 only (no AVX-512), no external calls.
 *
 *  A, B : n x n x n arrays, element (i,j,k) at ((i*n + j)*n + k)*8.
 *
 *  Register map (kept live for the whole call):
 *      %rbx    tsteps countdown
 *      %rdi    cnt = n-2        (planes to visit, rows per plane to visit)
 *      %rsi    nv  = cnt >> 2   (full 4-double chunks per row)
 *      %r12    A
 *      %r13    B
 *      %r14    +row   stride in bytes ( +8*n )
 *      %r8     -row   stride in bytes ( -8*n )
 *      %r15    +plane stride in bytes ( +8*n*n )
 *      %r9     -plane stride in bytes ( -8*n*n )
 *      %ymm15  0.125 broadcast
 *  scratch:
 *      %rax    source pointer (element (i,j,k) of the chunk processed)
 *      %rcx    destination pointer
 *      %rdx    loop counter
 *      %r10    rows   left in the current plane
 *      %r11    planes left
 *
 *  The expression evaluated for every interior point is exactly
 *      out = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
 *      d_i = (A[i+1][j][k] - 2*c) + A[i-1][j][k]      (likewise j,k)
 *  evaluated in that (left to right) order; multiplying by 0.125 is exact.
 * ------------------------------------------------------------------ */

        .section        .rodata
        .p2align        5
.LC0:
        .quad           0x3fc0000000000000              /* 0.125 */

        .text

/* CHUNK: 4 consecutive interior points along k.
 *        %rax -> source element k, %rcx -> destination element k (base,
 *        OFF additional byte displacement).
 *        C = centre vector, C2 = 2*centre, T1/T2 scratch.
 *        dv is the vector element order applied to C.                  */
        .macro  CHUNK OFF, C, C2, T1, T2
        vmovupd         \OFF(%rax), \C
        vaddpd          \C, \C, \C2
        vmovupd         \OFF(%rax, %r15), \T1
        vsubpd          \C2, \T1, \T1
        vmovupd         \OFF(%rax, %r9), \T2
        vaddpd          \T2, \T1, \T1
        vmulpd          %ymm15, \T1, \T1
        vaddpd          \T1, \C, \C
        vmovupd         \OFF(%rax, %r14), \T1
        vsubpd          \C2, \T1, \T1
        vmovupd         \OFF(%rax, %r8), \T2
        vaddpd          \T2, \T1, \T1
        vmulpd          %ymm15, \T1, \T1
        vaddpd          \T1, \C, \C
        vmovupd         (\OFF)+8(%rax), \T1
        vsubpd          \C2, \T1, \T1
        vmovupd         (\OFF)-8(%rax), \T2
        vaddpd          \T2, \T1, \T1
        vmulpd          %ymm15, \T1, \T1
        vaddpd          \T1, \C, \C
        vmovupd         \C, \OFF(%rcx)
        .endm

/* TAIL: same as CHUNK for a single point (SSE2/AVX scalar lane).      */
        .macro  TAIL C, C2, T1, T2
        vmovsd          (%rax), \C
        vaddsd          \C, \C, \C2
        vmovsd          (%rax, %r15), \T1
        vsubsd          \C2, \T1, \T1
        vmovsd          (%rax, %r9), \T2
        vaddsd          \T2, \T1, \T1
        vmulsd          %xmm15, \T1, \T1
        vaddsd          \T1, \C, \C
        vmovsd          (%rax, %r14), \T1
        vsubsd          \C2, \T1, \T1
        vmovsd          (%rax, %r8), \T2
        vaddsd          \T2, \T1, \T1
        vmulsd          %xmm15, \T1, \T1
        vaddsd          \T1, \C, \C
        vmovsd          8(%rax), \T1
        vsubsd          \C2, \T1, \T1
        vmovsd          -8(%rax), \T2
        vaddsd          \T2, \T1, \T1
        vmulsd          %xmm15, \T1, \T1
        vaddsd          \T1, \C, \C
        vmovsd          \C, (%rcx)
        .endm

/* SWEEP: copy the interior of SRC into DST using the 7 point stencil.
 *        %rax/%rcx are walked over all interior k of every interior row
 *        of every interior plane.                                       */
        .macro  SWEEP SRC, DST
        leaq            (\SRC, %r15), %rax
        leaq            (%rax, %r14), %rax
        addq            $8, %rax                /* -> (1,1,1)          */
        leaq            (\DST, %r15), %rcx
        leaq            (%rcx, %r14), %rcx
        addq            $8, %rcx                /* -> (1,1,1)          */

        movq            %rdi, %r11              /* planes left         */
1:
        movq            %rdi, %r10              /* rows left in plane  */
2:
        /* ---- 4-wide vector chunks: nv = (%rsi) ----               */
        movq            %rsi, %rdx
        shrq            $1, %rdx                /* pairs of chunks     */
        jz              4f
3:
        CHUNK           0, %ymm0, %ymm1, %ymm2, %ymm3
        CHUNK           32, %ymm4, %ymm5, %ymm6, %ymm7
        addq            $64, %rax
        addq            $64, %rcx
        decq            %rdx
        jnz             3b
4:
        testq           $1, %rsi                /* one chunk left?     */
        jz              6f
        CHUNK           0, %ymm0, %ymm1, %ymm2, %ymm3
        addq            $32, %rax
        addq            $32, %rcx
6:
        /* ---- scalar tail: cnt & 3 points ----                      */
        movq            %rdi, %rdx
        andq            $3, %rdx
        jz              8f
7:
        TAIL            %xmm0, %xmm1, %xmm2, %xmm3
        addq            $8, %rax
        addq            $8, %rcx
        decq            %rdx
        jnz             7b
8:
        addq            $16, %rax               /* next row, k = 1     */
        addq            $16, %rcx
        decq            %r10
        jnz             2b

        leaq            (%rax, %r14, 2), %rax   /* next plane, j = 1   */
        leaq            (%rcx, %r14, 2), %rcx
        decq            %r11
        jnz             1b
        .endm

/* ------------------------------------------------------------------ */
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx                      /* tsteps              */
        movq    %rsi, %rdi                      /* n                   */
        movq    %rdx, %r12                      /* A                   */
        movq    %rcx, %r13                      /* B                   */

        leaq    0(,%rsi,8), %r14                /* +row  = +8n         */
        movq    %r14, %r8
        negq    %r8                             /* -row  = -8n         */
        imulq   %rsi, %rsi                      /* rsi = n*n           */
        leaq    0(,%rsi,8), %r15                /* +plane = +8n^2      */
        movq    %r15, %r9
        negq    %r9                             /* -plane = -8n^2      */

        leaq    -2(%rdi), %rdi                  /* cnt = n-2           */
        movq    %rdi, %rsi
        shrq    $2, %rsi                        /* nv  = cnt >> 2      */

        vbroadcastsd    .LC0(%rip), %ymm15

        testq   %rbx, %rbx
        jle     .Ldone

        .p2align      4
.Ltloop:
        SWEEP   %r12, %r13                      /* B interior <- A     */
        SWEEP   %r13, %r12                      /* A interior <- B     */
        decq    %rbx
        jne     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size           heat3d, .-heat3d
