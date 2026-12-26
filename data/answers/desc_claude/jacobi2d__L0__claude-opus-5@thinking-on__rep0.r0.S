/* jacobi2d: 2-D Jacobi-style 5-point stencil, AVX/AVX2 implementation
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The floating point operation order matches the reference C code exactly:
 *   0.2 * ((((center + left) + right) + down) + up)
 * so results are bit-identical to the scalar reference.
 */

    .section .rodata
    .align 8
.Lc_02:
    .double 0.2

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/* ---------------------------------------------------------------------------
 * SWEEP macro: one full interior sweep  dst[i][j] = 0.2*stencil(src)
 *
 * In:   %r8  = src base pointer
 *       %r9  = dst base pointer
 *       %rbx = m   = n - 2   (number of interior elements per row/col)
 *       %rbp = n*8 (row stride in bytes)
 *       %ymm15 = { 0.2, 0.2, 0.2, 0.2 }
 *
 * Clobbers: %rax %rcx %rdx %rsi %rdi %r10 %r11 %ymm0 %ymm1
 * ------------------------------------------------------------------------- */
.macro SWEEP
    lea     8(%r8,%rbp), %rax          /* %rax = &src[1*n + 1]   (center)   */
    mov     %rax, %rsi
    sub     %rbp, %rsi                 /* %rsi = &src[0*n + 1]   (up)       */
    lea     (%rax,%rbp), %rdi          /* %rdi = &src[2*n + 1]   (down)     */
    lea     8(%r9,%rbp), %rdx          /* %rdx = &dst[1*n + 1]              */
    mov     %rbx, %r10                 /* row counter = m                   */

.Lrow\@:
    xor     %r11, %r11                 /* byte offset within the row        */
    mov     %rbx, %rcx                 /* remaining columns                 */

    cmp     $8, %rcx
    jb      .L4chk\@

    /* ---- main loop: 8 doubles (2 x ymm) per iteration ---- */
.L8\@:
    vmovupd (%rax,%r11), %ymm0
    vmovupd 32(%rax,%r11), %ymm1
    vaddpd  -8(%rax,%r11), %ymm0, %ymm0        /* + left  */
    vaddpd  24(%rax,%r11), %ymm1, %ymm1
    vaddpd  8(%rax,%r11), %ymm0, %ymm0         /* + right */
    vaddpd  40(%rax,%r11), %ymm1, %ymm1
    vaddpd  (%rdi,%r11), %ymm0, %ymm0          /* + down  */
    vaddpd  32(%rdi,%r11), %ymm1, %ymm1
    vaddpd  (%rsi,%r11), %ymm0, %ymm0          /* + up    */
    vaddpd  32(%rsi,%r11), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rdx,%r11)
    vmovupd %ymm1, 32(%rdx,%r11)
    add     $64, %r11
    sub     $8, %rcx
    cmp     $8, %rcx
    jae     .L8\@

.L4chk\@:
    cmp     $4, %rcx
    jb      .Ltailchk\@
    /* ---- one 4-wide block ---- */
    vmovupd (%rax,%r11), %ymm0
    vaddpd  -8(%rax,%r11), %ymm0, %ymm0
    vaddpd  8(%rax,%r11), %ymm0, %ymm0
    vaddpd  (%rdi,%r11), %ymm0, %ymm0
    vaddpd  (%rsi,%r11), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11)
    add     $32, %r11
    sub     $4, %rcx

.Ltailchk\@:
    test    %rcx, %rcx
    jz      .Lrowdone\@

    /* ---- scalar remainder (0..3 elements) ---- */
.Ltail\@:
    vmovsd  (%rax,%r11), %xmm0
    vaddsd  -8(%rax,%r11), %xmm0, %xmm0
    vaddsd  8(%rax,%r11), %xmm0, %xmm0
    vaddsd  (%rdi,%r11), %xmm0, %xmm0
    vaddsd  (%rsi,%r11), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r11)
    add     $8, %r11
    dec     %rcx
    jnz     .Ltail\@

.Lrowdone\@:
    add     %rbp, %rax
    add     %rbp, %rsi
    add     %rbp, %rdi
    add     %rbp, %rdx
    dec     %r10
    jnz     .Lrow\@
.endm

/* ------------------------------------------------------------------------- */

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone                     /* tsteps <= 0 : nothing to do       */

    mov     %rdi, %r15                 /* tsteps                            */
    mov     %rsi, %r14                 /* n                                 */
    mov     %rdx, %r12                 /* A                                 */
    mov     %rcx, %r13                 /* B                                 */

    mov     %r14, %rbx
    sub     $2, %rbx                   /* m = n - 2                         */
    jle     .Ldone                     /* no interior points                */

    mov     %r14, %rbp
    shl     $3, %rbp                   /* n * 8  (row stride in bytes)      */

    vbroadcastsd .Lc_02(%rip), %ymm15  /* { 0.2, 0.2, 0.2, 0.2 }            */

.Ltloop:
    /* B <- stencil(A) */
    mov     %r12, %r8
    mov     %r13, %r9
    SWEEP

    /* A <- stencil(B) */
    mov     %r13, %r8
    mov     %r12, %r9
    SWEEP

    dec     %r15
    jnz     .Ltloop

    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
