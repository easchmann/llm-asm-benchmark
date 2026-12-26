/* jacobi2d: void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register allocation (after prologue):
 *   r12 = tsteps counter      r14 = A            r15 = B
 *   rbx = n*8 (row stride)    r13 = -(n*8)       rbp = n-2 (interior count)
 *   r8  = src base            r9  = dst base     rax = phase counter (2)
 *   rsi = rows remaining      rdi = src row ptr  r10 = dst row ptr
 *   rcx = cols remaining      r11 = byte offset  rdx = scratch addr
 *   ymm0 = broadcast 0.2
 *
 * Summation order matches the C source: ((((c + l) + r) + down) + up) * 0.2
 */

    .section .rodata
    .align 8
.Lc02:
    .quad   0x3FC999999999999A          /* 0.2 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12                  /* tsteps */
    mov     %rdx, %r14                  /* A */
    mov     %rcx, %r15                  /* B */

    lea     0(,%rsi,8), %rbx            /* nb = n*8 */
    mov     %rbx, %r13
    neg     %r13                        /* -nb */

    mov     %rsi, %rbp
    sub     $2, %rbp                    /* count = n-2 */
    jle     .Ldone                      /* nothing to do if n < 3 */
    test    %r12, %r12
    jle     .Ldone

    vbroadcastsd .Lc02(%rip), %ymm0

.Lt:                                    /* ---- time step loop ---- */
    mov     %r14, %r8                   /* src = A */
    mov     %r15, %r9                   /* dst = B */
    mov     $2, %rax                    /* two half-steps per time step */

.Lphase:                                /* ---- one sweep src -> dst ---- */
    mov     %rbp, %rsi                  /* rows remaining = n-2 */
    lea     (%r8,%rbx), %rdi            /* src row 1 */
    lea     (%r9,%rbx), %r10            /* dst row 1 */

.Lrow:
    mov     %rbp, %rcx                  /* columns remaining */
    xor     %r11, %r11                  /* byte offset, points at element j-1 */

    cmp     $8, %rcx
    jb      .Lv4chk

.Lv8:                                   /* 8 doubles per iteration */
    lea     8(%rdi,%r11), %rdx          /* &src[i][j] */
    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm5
    vaddpd  -8(%rdx), %ymm2, %ymm2      /* + left */
    vaddpd  24(%rdx), %ymm5, %ymm5
    vaddpd  8(%rdx), %ymm2, %ymm2       /* + right */
    vaddpd  40(%rdx), %ymm5, %ymm5
    vaddpd  (%rdx,%rbx), %ymm2, %ymm2   /* + row i+1 */
    vaddpd  32(%rdx,%rbx), %ymm5, %ymm5
    vaddpd  (%rdx,%r13), %ymm2, %ymm2   /* + row i-1 */
    vaddpd  32(%rdx,%r13), %ymm5, %ymm5
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm2, 8(%r10,%r11)
    vmovupd %ymm5, 40(%r10,%r11)
    add     $64, %r11
    sub     $8, %rcx
    cmp     $8, %rcx
    jae     .Lv8

.Lv4chk:
    cmp     $4, %rcx
    jb      .Ltailchk

    lea     8(%rdi,%r11), %rdx          /* one 4-wide block */
    vmovupd (%rdx), %ymm2
    vaddpd  -8(%rdx), %ymm2, %ymm2
    vaddpd  8(%rdx), %ymm2, %ymm2
    vaddpd  (%rdx,%rbx), %ymm2, %ymm2
    vaddpd  (%rdx,%r13), %ymm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, 8(%r10,%r11)
    add     $32, %r11
    sub     $4, %rcx

.Ltailchk:
    test    %rcx, %rcx
    jz      .Lrowend

.Ltail:                                 /* scalar remainder */
    lea     8(%rdi,%r11), %rdx
    vmovsd  (%rdx), %xmm2
    vaddsd  -8(%rdx), %xmm2, %xmm2
    vaddsd  8(%rdx), %xmm2, %xmm2
    vaddsd  (%rdx,%rbx), %xmm2, %xmm2
    vaddsd  (%rdx,%r13), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 8(%r10,%r11)
    add     $8, %r11
    dec     %rcx
    jnz     .Ltail

.Lrowend:
    add     %rbx, %rdi
    add     %rbx, %r10
    dec     %rsi
    jnz     .Lrow

    /* swap src/dst for the second half-step */
    xchg    %r8, %r9
    dec     %rax
    jnz     .Lphase

    dec     %r12
    jnz     .Lt

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
