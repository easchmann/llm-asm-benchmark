/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler (AT&T syntax), x86-64 System V.
 * Uses AVX (256-bit) for the 4-wide inner loop and SSE scalar ops
 * for the remainder columns.  No AVX-512, no external calls.
 */

    .text

/* DO_PASS src, dst : one Jacobi sweep computing dst[i][j] from src.
 * Clobbers: rax, rcx, rdx, rsi, r8-r11, xmm/ymm0-4.
 * Uses (preserved by caller): rbx = n, r15 = n*8 (row stride bytes),
 * ymm5 = broadcast 0.2. */
.macro DO_PASS src, dst
    mov     rsi, rbx
    sub     rsi, 2                  /* number of interior rows */
    lea     r9,  [\src + r15]       /* r9 = src row 1           */
    lea     r10, [\dst + r15]       /* r10 = dst row 1          */
    mov     r11, \src               /* r11 = src row 0 (up)     */
    lea     rax, [r9 + r15]         /* rax = src row 2 (down)   */
1:
    mov     rcx, rbx
    sub     rcx, 2
    shr     rcx, 2                  /* number of full 4-wide blocks */
    mov     rdx, rbx
    sub     rdx, 2
    and     rdx, 3                  /* scalar remainder count  */
    mov     r8, 8                   /* byte offset of j = 1 in a row */
    test    rcx, rcx
    je      3f
2:  /* vector loop: columns j, j+1, j+2, j+3 with j = r8/8 */
    vmovupd ymm0, [r9 + r8]         /* center                  */
    vmovupd ymm1, [r9 + r8 - 8]     /* j-1 .. j+2              */
    vmovupd ymm2, [r9 + r8 + 8]     /* j+1 .. j+4              */
    vmovupd ymm3, [r11 + r8]        /* upper neighbor row      */
    vmovupd ymm4, [rax + r8]        /* lower neighbor          */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm0, ymm0, ymm5        /* * 0.2                   */
    vmovupd [r10 + r8], ymm0
    add     r8, 32
    dec     rcx
    jnz     2b
3:
    test    rdx, rdx
    je      4f
3:  /* scalar loop for the remaining (n-2) % 4 columns */
    vmovsd  xmm0, [r9 + r8]         /* center                  */
    vmovsd  xmm1, [r9 + r8 - 8]     /* left                    */
    vmovsd  xmm2, [r9 + r8 + 8]     /* right                   */
    vmovsd  xmm3, [r11 + r8]        /* up                      */
    vmovsd  xmm4, [rax + r8]        /* down                    */
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vaddsd  xmm0, xmm0, xmm3
    vaddsd  xmm0, xmm0, xmm4
    vmulsd  xmm0, xmm0, xmm5        /* * 0.2                   */
    vmovsd  [r10 + r8], xmm0
    add     r8, 8
    dec     rdx
    jnz     3b
4:
    /* advance to next row */
    mov     r11, r9                 /* up row for next iteration */
    add     r9,  r15
    add     r10, r15
    lea     rax, [r9 + r15]
    dec     rsi
    jnz     1b
.endm

    .globl  jacobi2d
    .p2align 4
jacobi2d:
    /* prologue */
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbx, rsi                /* n                          */
    mov     r14, rdi                /* tsteps                     */
    mov     r12, rdx                /* A                          */
    mov     r13, rcx                /* B                          */
    mov     r15, rbx
    shl     r15, 3                  /* row stride in bytes = 8*n  */

    vbroadcastsd ymm5, [rip+LC0]    /* ymm5 = 0.2 broadcast       */

.Ltime_loop:
    DO_PASS r12, r13                /* B[i][j] <- stencil of A    */
    DO_PASS r13, r12                /* A[i][j] <- stencil of B    */
    dec     r14
    jnz     .Ltime_loop

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

    .section .rodata
    .align  8
LC0:
    .double 0.2
