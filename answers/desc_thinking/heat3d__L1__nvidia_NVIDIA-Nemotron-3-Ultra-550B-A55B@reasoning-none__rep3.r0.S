#include <immintrin.h>

/* 3-D heat equation solver (Jacobi iteration)
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n×n×n arrays, laid out with k fastest (C order).
 * Only interior points 1..n-2 are updated.
 */
.globl heat3d
.type  heat3d,@function
.section .text
.align 32
heat3d:
    /* ---------- prologue & argument copy ---------- */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %r14        /* n */
    movq    %rdx, %r13        /* A base */
    movq    %rcx, %r12        /* B base */

    /* ---------- pre-compute loop invariants ---------- */
    movq    %r14, %rax        /* n */
    imulq   %r14, %rax        /* n*n */
    movq    %rax, %rbx        /* rbx = n² */

    /* n2 = n*n, n2m2 = (n-2)*(n-2) */
    leaq    -2(%r14), %rax    /* n-2 */
    imulq   %rax, %rax
    movq    %rax, %rbp        /* rbp = n2m2 */

    /* plane_sz = (n-2)*n */
    leaq    -2(%r14), %rax
    imulq   %r14, %rax
    movq    %rax, %r10        /* r10 = plane_stride = (n-2)*n */

    /* line_stride = n-2 */
    leaq    -2(%r14), %r11    /* r11 = line_stride */

    /* start_idx = n² + n + 1  (i=1, j=1, k=1) */
    movq    %rbx, %rax
    addq    %r14, %rax
    addq    $1, %rax
    movq    %rax, %r9         /* r9 = base index of first interior point */

    /* ---------- constants ---------- */
    vmovsd  .LC0(%rip), %xmm0         /* 0.125 */
    vinsertf128 $1, .LC0(%rip), %ymm0, %ymm0   /* broadcast 0.125 to ymm0 */
    vmovsd  .LC1(%rip), %xmm1         /* -2.0 */
    vinsertf128 $1, .LC1(%rip), %ymm1, %ymm1

    /* ================================================================
     * MAIN TIME-STEP LOOP
     * =============================================================== */
.L_tstep_loop:
    testq   %r15, %r15
    jle     .L_done_tsteps

    /* ---------- SWEEP 1 :  B <- f(A) ---------- */
    movq    %r13, %rdi        /* src = A */
    movq    %r12, %rsi        /* dst = B */
    call    .L_sweep

    /* ---------- SWEEP 2 :  A <- f(B) ---------- */
    movq    %r12, %rdi        /* src = B */
    movq    %r13, %rsi        /* dst = A */
    call    .L_sweep

    decq    %r15
    jmp     .L_tstep_loop

.L_done_tsteps:
    /* ---------- epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
 * SWEEP KERNEL
 *   rdi = src base, rsi = dst base
 *   uses: rbx=n², r9=start_idx, r10=plane_stride, r11=line_stride,
 *         rbp=n2m2, r14=n, ymm0=0.125, ymm1=-2.0
 * =============================================================== */
.align 32
.L_sweep:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        /* src */
    movq    %rsi, %r12        /* dst */

    /* plane loop */
    xorq    %r14, %r14        /* plane = 0 .. n2m2-1 */
.L_plane_loop:
    cmpq    %rbp, %r14
    jge     .L_sweep_done

    /* line loop */
    xorq    %r15, %r15        /* line = 0 .. n-3 */
.L_line_loop:
    cmpq    %r11, %r15
    jge     .L_next_plane

    /* vector loop over k */
    leaq    (%r13,%r9,8), %rdi        /* src + start_idx */
    leaq    (%r12,%r9,8), %rsi        /* dst + start_idx */
    addq    %r14, %rdi                /* + plane*(n-2)*n   (r14 in elements, not bytes) */
    addq    %r14, %rsi
    addq    %r15, %rdi                /* + line*(n-2)      */
    addq    %r15, %rsi

    /* convert element offsets to byte offsets (already done by ,8 above) */

    xorq    %rax, %rax        /* vec = 0 .. (n-2)/4 - 1 */
.L_vec_loop:
    leaq    -1(%r14), %rdx
    /* --- load 7 stencils for 4-wide vector --- */
    /* center */
    vmovupd (%rdi,%rax,8), %ymm2
    /* k-1 */
    vmovupd -8(%rdi,%rax,8), %ymm3
    /* k+1 */
    vmovupd 8(%rdi,%rax,8), %ymm4
    /* j-1 (prev line) */
    leaq    -8(%r11,%rdi,1), %rbx
    vmovupd (%rbx,%rax,8), %ymm5
    /* j+1 (next line) */
    leaq    8(%r11,%rdi,1), %rbx
    vmovupd (%rbx,%rax,8), %ymm6
    /* i-1 (prev plane) */
    leaq    -8(%r10,%rdi,1), %rbx
    vmovupd (%rbx,%rax,8), %ymm7
    /* i+1 (next plane) */
    leaq    8(%r10,%rdi,1), %rbx
    vmovupd (%rbx,%rax,8), %ymm8

    /* ---- compute Laplacian * 0.125 ---- */
    /* x-direction (k) */
    vaddpd  %ymm3, %ymm4, %ymm9
    vfmadd213pd %ymm1, %ymm2, %ymm9       /* k-1 + k+1 - 2*center */
    /* y-direction (j) */
    vaddpd  %ymm5, %ymm6, %ymm10
    vfmadd213pd %ymm1, %ymm2, %ymm10
    /* z-direction (i) */
    vaddpd  %ymm7, %ymm8, %ymm11
    vfmadd213pd %ymm1, %ymm2, %ymm11

    /* sum three directions */
    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm11, %ymm9, %ymm9

    /* scale by 0.125 */
    vmulpd  %ymm0, %ymm9, %ymm9

    /* add center */
    vaddpd  %ymm2, %ymm9, %ymm9

    /* store */
    vmovupd %ymm9, (%rsi,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .L_vec_loop

    /* ---- remainder loop (scalar) ---- */
    movq    %rax, %rdx
.L_scalar_loop:
    cmpq    %r11, %rdx
    jge     .L_next_line

    /* compute scalar version */
    movsd   (%rdi,%rdx,8), %xmm2          /* center */
    movsd   -8(%rdi,%rdx,8), %xmm3        /* k-1 */
    movsd   8(%rdi,%rdx,8), %xmm4         /* k+1 */
    movsd   -8(%r11,%rdi,%rdx,8), %xmm5   /* j-1 */
    movsd   8(%r11,%rdi,%rdx,8), %xmm6    /* j+1 */
    movsd   -8(%r10,%rdi,%rdx,8), %xmm7   /* i-1 */
    movsd   8(%r10,%rdi,%rdx,8), %xmm8    /* i+1 */

    addsd   %xmm3, %xmm4
    subsd   %xmm2, %xmm4
    subsd   %xmm2, %xmm4                  /* k-1 + k+1 - 2*center */

    addsd   %xmm5, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6

    addsd   %xmm7, %xmm8
    subsd   %xmm2, %xmm8
    subsd   %xmm2, %xmm8

    addsd   %xmm6, %xmm4
    addsd   %xmm8, %xmm4
    mulsd   .LC0(%rip), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .L_scalar_loop

.L_next_line:
    incq    %r15
    jmp     .L_line_loop

.L_next_plane:
    incq    %r14
    jmp     .L_plane_loop

.L_sweep_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
 * CONSTANTS
 * =============================================================== */
.section .rodata
.align 32
.LC0:
    .long 0x00000000
    .long 0x3fc00000          /* 0.125 */
.LC1:
    .long 0x00000000
    .long 0xc0000000          /* -2.0 */

.size heat3d, .-heat3d
