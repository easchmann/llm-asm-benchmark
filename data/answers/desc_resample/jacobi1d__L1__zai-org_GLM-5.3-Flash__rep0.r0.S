/* jacobi1d - 1D Jacobi stencil, two sweeps per timestep:
   B[i] = (A[i-1]+A[i]+A[i+1])/3, then A[i] = (B[i-1]+B[i]+B[i+1])/3
   for i in [1, n-2]. Boundaries A[0], A[n-1], B[0], B[n-1] untouched. */

    .text
    .globl jacobi1d
    .type   jacobi1d, @function

/* Registers inside one sweep (macro STENCIL):
   %rsi = src pointer, %rdi = dst pointer, %r8 = n
   %r9  = element index i, %r10 = n-5 (last vector start), %rdx = n-2 (last scalar index)
   %ymm3 = 3.0 vector, %xmm4 = 3.0 scalar, %ymm0-2 scratch                         */

.macro STENCIL
    leaq    -5(%r8), %r10           /* vector loop limit: i <= n-5  (i+3 <= n-2) */
    leaq    -2(%r8), %rdx           /* scalar loop limit: i <= n-2              */
    movq    $1, %r9
    cmpq    %r10, %r9
    jg      9f                      /* n < 6: everything scalar                 */
1:  /* vectorized: B[i..i+3] = (A[i-1..i+2]+A[i..i+3]+A[i+1..i+4])/3 */
    vmovupd -8(%rsi,%r9,8), %ymm0
    vmovupd (%rsi,%r9,8), %ymm1
    vmovupd 8(%rsi,%r9,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0     /* (A[i-1]+A[i]) per lane                   */
    vaddpd  %ymm2, %ymm0, %ymm0     /* + A[i+1] per lane                        */
    vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                                    */
    vmovupd %ymm0, (%rdi,%r9,8)
    addq    $4, %r9
    cmpq    %r10, %r9
    jle     1b
9:  /* scalar remainder */
    cmpq    %rdx, %r9
    jg      8f
2:  movsd   -8(%rsi,%r9,8), %xmm0
    addsd   (%rsi,%r9,8), %xmm0
    addsd   8(%rsi,%r9,8), %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%rdi,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jle     2b
8:
.endm

jacobi1d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    movq    %rsi, %r8               /* r8 = n (persists across sweeps)          */
    movq    %rdi, %r11              /* r11 = tsteps counter                     */
    movq    %rdx, %rsi              /* rsi = src pointer (starts as A)          */
    movq    %rcx, %rdi              /* rdi = dst pointer (starts as B)          */
    vmovapd three_v(%rip), %ymm3    /* vector of 3.0                            */
    movsd   three_s(%rip), %xmm4    /* scalar 3.0                               */

.Ltimestep:
    STENCIL                         /* B[i] from A[i-1..i+1]                    */
    /* swap src and dst: next sweep reads the just-written array */
    movq    %rdi, %rax
    movq    %rsi, %rdi              /* dst = old src (A)                        */
    movq    %rax, %rsi              /* src = old dst (new B)                    */
    STENCIL                         /* A[i] from B[i-1..i+1]                    */
    decq    %r11
    jnz     .Ltimestep

    vzeroupper
    ret
.Lfe1:
    .size   jacobi1d, .Lfe1-jacobi1d

    .section .rodata
    .balign 32
three_v:
    .double 3.0, 3.0, 3.0, 3.0
three_s:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
