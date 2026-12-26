/* jacobi1d.S
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * SysV AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    /* if n-1 <= 1 (n <= 2) nothing to do; but spec says n>=3, still guard */
    cmp     $3, %rsi
    jl      .Ldone_all

    /* loop count for inner loops: m = n - 2 (number of elements 1..n-2) */
    mov     %rsi, %r8
    sub     $2, %r8
    cmp     $0, %r8
    jle     .Ldone_all

    test    %rdi, %rdi
    jle     .Ldone_all

    mov     $0x3FD5555555555555, %rax   /* 1.0/3.0 */
    movq    %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor     %r9, %r9          /* t = 0 */

.Ltime_loop:
    /* ---- pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0, for i=1..n-2 ---- */
    mov     $1, %r10          /* i = 1 */
    mov     %r8, %r11         /* m = n-2 */
    add     $1, %r11          /* last valid i index is n-2, loop while i <= n-2 => i < n-1 */
    /* simpler: iterate i from 1 to n-2 inclusive, count = n-2 */
    mov     %r8, %r11         /* count = n-2 */

    /* AVX2: process 4 doubles at a time */
    mov     %r11, %rax
    shr     $2, %rax          /* number of full vector iterations */
    mov     %r11, %rbx
    and     $3, %rbx          /* remainder */

    mov     $1, %r10          /* current i */
    test    %rax, %rax
    jz      .Lp1_rem

.Lp1_vec:
    /* load A[i-1..i+2] (4 elems), A[i..i+3], A[i+1..i+4] */
    vmovupd -8(%rdx,%r10,8), %ymm1   /* A[i-1 .. i+2] */
    vmovupd (%rdx,%r10,8), %ymm2     /* A[i .. i+3] */
    vmovupd 8(%rdx,%r10,8), %ymm3    /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r10,8)
    add     $4, %r10
    dec     %rax
    jnz     .Lp1_vec

.Lp1_rem:
    test    %rbx, %rbx
    jz      .Lp1_done
.Lp1_rem_loop:
    movsd   -8(%rdx,%r10,8), %xmm1
    addsd   (%rdx,%r10,8), %xmm1
    addsd   8(%rdx,%r10,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%r10,8)
    inc     %r10
    dec     %rbx
    jnz     .Lp1_rem_loop

.Lp1_done:

    /* ---- pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0, for i=1..n-2 ---- */
    mov     %r8, %r11
    mov     %r11, %rax
    shr     $2, %rax
    mov     %r11, %rbx
    and     $3, %rbx

    mov     $1, %r10
    test    %rax, %rax
    jz      .Lp2_rem

.Lp2_vec:
    vmovupd -8(%rcx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmovupd 8(%rcx,%r10,8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r10,8)
    add     $4, %r10
    dec     %rax
    jnz     .Lp2_vec

.Lp2_rem:
    test    %rbx, %rbx
    jz      .Lp2_done
.Lp2_rem_loop:
    movsd   -8(%rcx,%r10,8), %xmm1
    addsd   (%rcx,%r10,8), %xmm1
    addsd   8(%rcx,%r10,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%r10,8)
    inc     %r10
    dec     %rbx
    jnz     .Lp2_rem_loop

.Lp2_done:

    inc     %r9
    cmp     %rdi, %r9
    jl      .Ltime_loop

.Ldone_all:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
