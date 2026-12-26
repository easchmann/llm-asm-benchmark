/* jacobi1d.s — 3-point Jacobi stencil, tsteps iterations.

   void jacobi1d(long tsteps, long n, double *A, double *B)

   System V AMD64, GNU as, AT&T syntax.  AVX (256-bit) only, no AVX-512.

   Each timestep:
     B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)   for 1 <= i <= n-2
     A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)   for 1 <= i <= n-2
   Elements 0 and n-1 of both arrays are never written (boundaries).

   Register usage:
     rdi : tsteps (timestep loop counter, clobbered)
     rbx : m = n - 2 (number of interior elements)
     rbp : v = m & ~3 (interior elements handled by 4-wide vector loop)
     r12 : A base, r13 : B base
     r14 : running source pointer (points at element index 1 of current phase)
     r15 : running destination pointer
     ymm2: broadcast 1/3 (low xmm lane used as scalar constant in tail loop)
     rax/rcx/rdx, ymm0/ymm1 : scratch
*/

    .text
    .globl jacobi1d

/* One phase: src array (\base_src) -> dst array (\base_dst).
   Vector loop handles 4 doubles per iteration, scalar tail handles the
   remaining 0..3 elements.  Both loops are pointer-bounded, so empty
   ranges fall through with no extra guard. */
.macro DO_PHASE base_src, base_dst
    lea    8(\base_src), %r14          /* src ptr -> element index 1      */
    lea    8(\base_dst), %r15          /* dst ptr -> element index 1      */
    lea    8(\base_src,%rbp,8), %rdx   /* vector part end pointer         */
    cmp    %rdx, %r14
    jae    90f
91:
    vmovupd -8(%r14), %ymm0            /* src[i-1 .. i+2]                 */
    vaddpd (%r14), %ymm0, %ymm0        /* + src[i .. i+3]                 */
    vmovupd 8(%r14), %ymm1             /* src[i+1 .. i+4]                 */
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm2, %ymm0, %ymm0         /* * (1/3)                         */
    vmovupd %ymm0, (%r15)              /* dst[i .. i+3]                   */
    add    $32, %r14
    add    $32, %r15
    cmp    %rdx, %r14
    jb     91b
90:
    lea    8(\base_src,%rbx,8), %rdx   /* full interior end pointer       */
    cmp    %rdx, %r14
    jae    80f
81:
    vmovsd -8(%r14), %xmm0
    vaddsd (%r14), %xmm0, %xmm0
    vmovsd 8(%r14), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm2, %xmm0, %xmm0         /* low lane of ymm2 = 1/3          */
    vmovsd %xmm0, (%r15)
    add    $8, %r14
    add    $8, %r15
    cmp    %rdx, %r14
    jb     81b
80:
.endm

jacobi1d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %rbx
    sub    $2, %rbx                    /* rbx = m = n - 2                 */
    mov    %rbx, %rbp
    and    $-4, %rbp                   /* rbp = v = m & ~3                */
    mov    %rdx, %r12                  /* r12 = A                         */
    mov    %rcx, %r13                  /* r13 = B                         */
    vbroadcastsd .LC0(%rip), %ymm2     /* ymm2 = broadcast 1.0/3.0        */

.Ltstep:
    DO_PHASE %r12, %r13                /* phase 1: A -> B                 */
    DO_PHASE %r13, %r12                /* phase 2: B -> A                 */
    dec    %rdi
    jnz    .Ltstep

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .section .rodata
    .align 8
.LC0:                                  /* double 1/3 = 0x3FD5555555555555 */
    .quad  0x3FD5555555555555
