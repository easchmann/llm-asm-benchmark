/* jacobi-2d stencil, x86-64 SysV, AVX/AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 * for 1 <= i,j <= n-2
 *
 * call-id: 763591
 */

        .section .rodata
        .align 8
.Lconst_0_2:
        .quad   0x3fc999999999999a      /* 0.2 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ------------------------------------------------------------------
 * One full sweep: dst interior <- 0.2 * stencil(src)
 *
 * inputs : \s  = src base pointer register
 *          \d  = dst base pointer register
 *          rsi = n
 *          r10 = row stride in bytes (n*8)
 *          r11 = number of bytes covered by the 4-wide vector part
 *                ( ((n-2)/4) * 32 )
 *          r12 = scalar tail element count ( (n-2) % 4 )
 *          ymm15 = broadcast 0.2
 * clobbers: rax, rbx, r8, r9, r13, r14, ymm0
 * ------------------------------------------------------------------ */
        .macro  SWEEP s, d
        leaq    (\s,%r10), %r8          /* &src[1][0] */
        leaq    (\d,%r10), %r9          /* &dst[1][0] */
        leaq    -2(%rsi), %r13          /* rows to process = n-2 */
1:                                      /* ---- row loop ---- */
        xorq    %r14, %r14              /* byte offset inside the row */
        testq   %r11, %r11
        je      3f
2:                                      /* ---- 4-wide vector loop ---- */
        leaq    8(%r8,%r14), %rax       /* &src[i][1 + 4k] */
        vmovupd (%rax), %ymm0           /* center            */
        vaddpd  -8(%rax), %ymm0, %ymm0  /* + left            */
        vaddpd  8(%rax), %ymm0, %ymm0   /* + right           */
        subq    %r10, %rax
        vaddpd  (%rax), %ymm0, %ymm0    /* + up              */
        addq    %r10, %rax
        addq    %r10, %rax
        vaddpd  (%rax), %ymm0, %ymm0    /* + down            */
        vmulpd  %ymm15, %ymm0, %ymm0    /* * 0.2             */
        vmovupd %ymm0, 8(%r9,%r14)
        addq    $32, %r14
        cmpq    %r11, %r14
        jb      2b
3:
        testq   %r12, %r12
        je      5f
        movq    %r12, %rbx
4:                                      /* ---- scalar tail ---- */
        leaq    8(%r8,%r14), %rax
        vmovsd  (%rax), %xmm0
        vaddsd  -8(%rax), %xmm0, %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        subq    %r10, %rax
        vaddsd  (%rax), %xmm0, %xmm0
        addq    %r10, %rax
        addq    %r10, %rax
        vaddsd  (%rax), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r9,%r14)
        addq    $8, %r14
        decq    %rbx
        jnz     4b
5:
        addq    %r10, %r8               /* next row */
        addq    %r10, %r9
        decq    %r13
        jnz     1b
        .endm

jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        testq   %rdi, %rdi
        jle     .Ldone                  /* nothing to do          */
        cmpq    $3, %rsi
        jl      .Ldone                  /* no interior points     */

        movq    %rsi, %r10
        shlq    $3, %r10                /* row stride in bytes    */

        leaq    -2(%rsi), %rax          /* m = n-2 interior cols  */
        movq    %rax, %r12
        andq    $3, %r12                /* tail element count     */
        shrq    $2, %rax                /* number of 4-vectors    */
        movq    %rax, %r11
        shlq    $5, %r11                /* bytes of vector part   */

        vbroadcastsd .Lconst_0_2(%rip), %ymm15

.Ltime_loop:
        SWEEP   %rdx, %rcx              /* A -> B */
        SWEEP   %rcx, %rdx              /* B -> A */
        decq    %rdi
        jnz     .Ltime_loop

        vzeroupper
.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
