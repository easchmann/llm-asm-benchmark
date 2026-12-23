/* jacobi1d - 3-point Jacobi stencil, two half-steps per timestep:
   B_i = (A[i-1]+A[i]+A[i+1])/3, then A_i = (B[i-1]+B[i]+B[i+1])/3
   for 1 <= i <= n-2. Boundaries are never written.

   System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
*/
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
/* PHASE: computes dst[] from src[] for all interior points.
   src = %rdx (base array), dst = %rcx (result array), %rsi = n (preserved).
   Clobbers: rax, r8, r9, r10, r11, r12, ymm0-ymm2. Uses ymm3 (= 3.0). */
    .macro PHASE
    lea     -2(%rsi), %rax          /* m = n - 2 interior elements */
    mov     %rdx, %r8               /* r8 = &src[i-1], i starts at 1  */
    lea     8(%rdx), %r9            /* r9 = &src[i]                   */
    lea     16(%rdx), %r10          /* r10 = &src[i+1]                */
    lea     8(%rcx), %r11           /* r11 = &dst[i]                  */
    mov     %rax, %r12
    shr     $2, %r12                /* number of full 4-double blocks */
    and     $3, %rax                /* remainder count (0..3)         */

    test    %r12, %r12
    jz      .Lrem\@
.Lvloop\@:
    vmovupd (%r8), %ymm0            /* src[i-1 .. i+2] */
    vmovupd (%r9), %ymm1            /* src[i   .. i+3] */
    vmovupd (%r10), %ymm2           /* src[i+1 .. i+4] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    dec     %r12
    jnz     .Lvloop\@
.Lrem\@:
    test    %rax, %rax
    jz      .Ldone\@
.Lsloop\@:
    vmovsd  (%r8), %xmm0
    vaddsd  (%r9), %xmm0, %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .Lsloop\@
.Ldone\@:
    .endm

jacobi1d:
    push    %r12
    vbroadcastsd .LC3(%rip), %ymm3   /* ymm3 = {3.0,3.0,3.0,3.0} throughout */

.Lstep:
    PHASE                            /* B interior from A */
    xchg    %rdx, %rcx
    PHASE                            /* A interior from B */
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lstep

    pop     %r12
    vzeroupper
    ret

    .size   jacobi1d, . - jacobi1d
