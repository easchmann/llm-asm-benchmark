/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The two inner loops of every time step are merged into "half steps": each
 * half step reads from src (rdx) and writes to dst (rcx), and the pointers are
 * swapped afterwards.  There are 2 * tsteps half steps, so after the loop the
 * pointers are back to A (rdx) and B (rcx).
 */

    .section .rodata
    .p2align 5
.LC0:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4
jacobi1d:
    /* rdi = number of half steps = 2 * tsteps */
    leaq    (%rdi,%rdi), %rdi

    /* r8 = 1 + ((n - 2) & -4): one past the vector part  */
    movq    %rsi, %r8
    subq    $2, %r8
    andq    $-4, %r8
    incq    %r8

    /* r9 = n - 1: one past the last interior element */
    leaq    -1(%rsi), %r9

    vbroadcastsd .LC0(%rip), %ymm2      /* 3.0 in all four lanes */

.Lhalf:
    movq    $1, %rax                    /* i = 1 */

    /* ---------- vector part: 4 interior elements per iteration ---------- */
    cmpq    %r8, %rax
    jae     .Lscalar
    .p2align 4
.Lvloop:
    vmovupd -8(%rdx,%rax,8), %ymm0       /* src[i-1 .. i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0  /* + src[i .. i+3]  */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0 /* + src[i+1 ..i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0          /* / 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)         /* dst[i .. i+3] */
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvloop

    /* ---------- scalar tail for the remaining interior elements ---------- */
.Lscalar:
    cmpq    %r9, %rax
    jae     .Lhalf_end
    .p2align 4
.Lsloop:
    vmovsd  -8(%rdx,%rax,8), %xmm0       /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0  /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0 /* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0          /* / 3.0 (low lane of ymm2) */
    vmovsd  %xmm0, (%rcx,%rax,8)         /* dst[i] */
    incq    %rax
    cmpq    %r9, %rax
    jb      .Lsloop

.Lhalf_end:
    xchgq   %rdx, %rcx                   /* swap source and destination */
    decq    %rdi
    jnz     .Lhalf

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
