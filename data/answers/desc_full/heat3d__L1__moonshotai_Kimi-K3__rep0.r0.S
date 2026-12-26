/* heat3d.S
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * 3D 7-point heat stencil, arrays stored with last index fastest:
 *   (i,j,k) -> ((i*n)+j)*n + k
 *
 * Each time step is B <- stencil(A) followed by A <- stencil(B).
 * We simply run 2*tsteps half-step passes, swapping src/dst each pass.
 * Only interior points [1, n-2]^3 are written, so the boundaries of
 * both arrays keep their initial values.
 *
 * The stencil expression is algebraically reassociated as:
 *   dst = 0.125 * (x- + x+ + y- + y+ + z- + z+) + 0.25 * center
 *
 * Uses AVX (4 doubles/vector) with a scalar tail.  No AVX-512.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---- setup (invariant across passes) ---- */
    mov     %rdx, %r8           /* r8  = src base (starts as A)      */
    mov     %rcx, %r9           /* r9  = dst base (starts as B)      */
    add     %rdi, %rdi          /* rdi = number of half-steps = 2*tsteps */

    mov     %rsi, %r10
    imul    %rsi, %r10          /* r10 = n*n                          */
    shl     $3, %r10            /* r10 = plane stride in bytes (n*n*8) */
    lea     -2(%rsi), %r11      /* r11 = m = n-2 (interior extent)    */
    lea     (,%rsi,8), %rax     /* rax = row stride in bytes (n*8)    */

    vbroadcastsd .Lc0125(%rip), %ymm14   /* 0.125 */
    vbroadcastsd .Lc025(%rip),  %ymm15   /* 0.25  */

    /* ================= pass loop ================= */
.Lpass:
    /* r12/r13 = src/dst pointers to plane i (start at i = 1) */
    mov     %r11, %rsi          /* i counter = m */
    lea     (%r8,%r10), %r12
    lea     (%r9,%r10), %r13

.Li_loop:
    /* r14/r15 = src/dst pointers to row (i, j) (start at j = 1) */
    mov     %r11, %rcx          /* j counter = m */
    lea     (%r12,%rax), %r14
    lea     (%r13,%rax), %r15

.Lj_loop:
    mov     $1, %edx            /* rdx = k, interior range 1..m */

    /* ---- vectorized k loop: 4 doubles per iteration ---- */
.Lkvec_check:
    lea     3(%rdx), %rbx       /* need k+3 <= m */
    cmp     %r11, %rbx
    jg      .Lkscal_check

    lea     (%r14,%rdx,8), %rbx /* rbx scratch: center address    */
    mov     %rbx, %rbp
    sub     %rax, %rbp          /* rbp = center - n*8  (base for y-/y+/z)   */
    sub     %r10, %rbx          /* rbx = center - n*n*8 (base for x-/x+)    */

    vmovupd (%rbp,%rax),   %ymm0        /* center c            */
    vmovupd 8(%rbp,%rax),  %ymm1        /* z+ (k+1)            */
    vmovupd -8(%rbp,%rax), %ymm2        /* z- (k-1)            */
    vmovupd (%rbp),        %ymm3        /* y-                  */
    vmovupd (%rbp,%rax,2), %ymm4        /* y+ (center-n8+2*n8) */
    vmovupd (%rbx),        %ymm5        /* x-                  */
    vmovupd (%rbx,%r10,2), %ymm6        /* x+ (center-nn+2*nn) */

    vaddpd  %ymm1, %ymm2, %ymm1         /* z+ + z-             */
    vaddpd  %ymm4, %ymm3, %ymm3         /* y- + y+             */
    vaddpd  %ymm6, %ymm5, %ymm5         /* x- + x+             */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1         /* sum of 6 neighbors  */
    vmulpd  %ymm14, %ymm1, %ymm1        /* * 0.125             */
    vmulpd  %ymm15, %ymm0, %ymm0        /* c * 0.25            */
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r15,%rdx,8)        /* store dst(i,j,k..k+3) */

    add     $4, %rdx
    jmp     .Lkvec_check

    /* ---- scalar tail ---- */
.Lkscal_check:
    cmp     %r11, %rdx
    jg      .Lkdone

    lea     (%r14,%rdx,8), %rbx
    mov     %rbx, %rbp
    sub     %rax, %rbp
    sub     %r10, %rbx

    vmovsd  (%rbp,%rax),   %xmm0        /* c   */
    vmovsd  8(%rbp,%rax),  %xmm1        /* z+  */
    vmovsd  -8(%rbp,%rax), %xmm2        /* z-  */
    vmovsd  (%rbp),        %xmm3        /* y-  */
    vmovsd  (%rbp,%rax,2), %xmm4        /* y+  */
    vmovsd  (%rbx),        %xmm5        /* x-  */
    vmovsd  (%rbx,%r10,2), %xmm6        /* x+  */

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r15,%rdx,8)

    add     $1, %rdx
    jmp     .Lkscal_check

.Lkdone:
    /* advance to next j row */
    add     %rax, %r14
    add     %rax, %r15
    sub     $1, %rcx
    jnz     .Lj_loop

    /* advance to next i plane */
    add     %r10, %r12
    add     %r10, %r13
    sub     $1, %rsi
    jnz     .Li_loop

    /* swap src/dst and repeat for the next half-step */
    xchg    %r8, %r9
    sub     $1, %rdi
    jnz     .Lpass

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .p2align 3
.Lc0125:
    .double 0.125
.Lc025:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
