/* jacobi1d: 5-point Jacobi stencil, two sweeps per timestep.
   void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
   Vectorized with AVX (4 doubles per iteration), using unaligned
   loads/stores so no peeling is required for any runtime n.
   Elements 1..n-2 are written; boundaries are preserved.
   The tail (n-2 not a multiple of 4) is handled element-by-element. */

    .section .rodata
    .align 32
.Lc_three_vec:
    .double 3.0, 3.0, 3.0, 3.0
    .align 8
.Lc_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq    %rdx, %r12              /* r12 = A */
    movq    %rcx, %r13              /* r13 = B */
    movq    %rsi, %r15              /* r15 = n */
    leaq    -1(%r15), %r10          /* r10 = n-1 (tail loop bound) */
    leaq    -2(%r15), %r14          /* m = n-2 elements to compute */
    andq    $-4, %r14               /* r14 = full = m & ~3 (multiple of 4) */
    movq    %rdi, %rbx              /* rbx = tsteps */
    vmovupd .Lc_three_vec(%rip), %ymm4   /* {3.0,3.0,3.0,3.0} */

.Ltloop:
    /* ---- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---- */
    xorl    %ecx, %ecx              /* rcx = vector element offset (i-1) */
.Lvec1:
    vmovupd (%r12,%rcx,8), %ymm0    /* A[i-1 .. i+2] */
    vmovupd 8(%r12,%rcx,8), %ymm1   /* A[i   .. i+3] */
    vmovupd 16(%r12,%rcx,8), %ymm2  /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r13,%rcx,8)   /* B[i .. i+3] */
    addq    $4, %rcx
    cmpq    %r14, %rcx
    jb      .Lvec1

    leaq    1(%r14), %rax           /* i = full + 1 */
.Ltail1:
    cmpq    %r10, %rax
    jae     .Lafter1                /* stop when i >= n-1 */
    movsd   -8(%r12,%rax,8), %xmm0  /* A[i-1] */
    addsd   (%r12,%rax,8), %xmm0    /* + A[i] */
    addsd   8(%r12,%rax,8), %xmm0   /* + A[i+1] */
    divsd   .Lc_three(%rip), %xmm0  /* / 3.0 */
    movsd   %xmm0, (%r13,%rax,8)    /* B[i] */
    incq    %rax
    jmp     .Ltail1
.Lafter1:

    /* ---- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---- */
    xorl    %ecx, %ecx
.Lvec2:
    vmovupd (%r13,%rcx,8), %ymm0    /* B[i-1 .. i+2] */
    vmovupd 8(%r13,%rcx,8), %ymm1   /* B[i   .. i+3] */
    vmovupd 16(%r13,%rcx,8), %ymm2  /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r12,%rcx,8)   /* A[i .. i+3] */
    addq    $4, %rcx
    cmpq    %r14, %rcx
    jb      .Lvec2

    leaq    1(%r14), %rax           /* i = full + 1 */
.Ltail2:
    cmpq    %r10, %rax
    jae     .Lafter2                /* stop when i >= n-1 */
    movsd   -8(%r13,%rax,8), %xmm0  /* B[i-1] */
    addsd   (%r13,%rax,8), %xmm0    /* + B[i] */
    addsd   8(%r13,%rax,8), %xmm0   /* + B[i+1] */
    divsd   .Lc_three(%rip), %xmm0  /* / 3.0 */
    movsd   %xmm0, (%r12,%rax,8)    /* A[i] */
    incq    %rax
    jmp     .Ltail2
.Lafter2:

    decq    %rbx
    jnz     .Ltloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
