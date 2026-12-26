    .text
    .globl heat3d
    .type heat3d, @function

/* ---------------------------------------------------------------
   void heat3d(long tsteps, long n, double *A, double *B)
     rdi = tsteps, rsi = n, rdx = A, rcx = B

   Per point:
     out = 0.25*c + 0.125*(ip + im + jp + jm + kp + km)
   --------------------------------------------------------------- */

/* Stack frame (relative to %rbp):
    -8   : n
   -16   : rowb   = n*8          (j stride, bytes)
   -24   : planeb = n*n*8        (i stride, bytes)
   -32   : A
   -40   : B
   -48   : tsteps counter
   -56   : vec_len  (# doubles done by the 4-wide loop) = (n-2) & ~3
   -64   : nm1 = n-1
*/

/* ===== macro: one full sweep, src -> dst =====
   Arguments are register names holding the base pointers.
   Uses: rax, rbx, rcx, rdx, rsi, rdi, r8..r15, ymm0-ymm7, ymm14, ymm15
*/
    .macro SWEEP srcbase, dstbase
    mov     \srcbase, %r12              /* src base */
    mov     \dstbase, %r13              /* dst base */

    mov     $1, %r8                     /* i = 1 */
9001:
    mov     -64(%rbp), %rax             /* n-1 */
    cmp     %rax, %r8
    jge     9009f                       /* i loop done */

    /* plane offsets */
    mov     %r8, %rax
    imul    -24(%rbp), %rax             /* i * planeb */
    mov     %r12, %r14
    add     %rax, %r14                  /* src + i plane */
    mov     %r13, %r15
    add     %rax, %r15                  /* dst + i plane */

    mov     $1, %r9                     /* j = 1 */
9002:
    mov     -64(%rbp), %rax
    cmp     %rax, %r9
    jge     9008f                       /* j loop done */

    /* row pointers */
    mov     %r9, %rax
    imul    -16(%rbp), %rax             /* j * rowb */
    mov     %r14, %r10
    add     %rax, %r10                  /* c  : src[i][j][0] */
    mov     %r15, %r11
    add     %rax, %r11                  /* d  : dst[i][j][0] */

    mov     -16(%rbp), %rbx             /* rowb */
    mov     -24(%rbp), %rsi             /* planeb */

    /* ---- 4-wide loop over k ---- */
    xor     %rcx, %rcx                  /* kk = 0 */
    mov     -56(%rbp), %rdi             /* vec_len */
9003:
    cmp     %rdi, %rcx
    jge     9005f

    lea     8(%r10,%rcx,8), %rdx        /* &c[k], k = 1+kk */

    vmovupd (%rdx), %ymm0               /* center */
    vmovupd -8(%rdx), %ymm1             /* k-1 */
    vmovupd 8(%rdx), %ymm2              /* k+1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdx,%rbx), %ymm2          /* j+1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rbx, %rax
    neg     %rax
    vmovupd (%rdx,%rax), %ymm2          /* j-1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdx,%rsi), %ymm2          /* i+1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rsi, %rax
    neg     %rax
    vmovupd (%rdx,%rax), %ymm2          /* i-1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm0, %ymm0        /* 0.25 * center */
    vmulpd  %ymm15, %ymm1, %ymm1        /* 0.125 * sum6  */
    vaddpd  %ymm1, %ymm0, %ymm0

    lea     8(%r11,%rcx,8), %rdx
    vmovupd %ymm0, (%rdx)

    add     $4, %rcx
    jmp     9003b

    /* ---- scalar tail over remaining k ---- */
9005:
    /* k index = 1 + kk ; stop when 1+kk >= n-1  i.e. kk >= n-2 */
    mov     -8(%rbp), %rdi
    sub     $2, %rdi                    /* n-2 */
9006:
    cmp     %rdi, %rcx
    jge     9007f

    lea     8(%r10,%rcx,8), %rdx

    vmovsd  (%rdx), %xmm0
    vmovsd  -8(%rdx), %xmm1
    vaddsd  8(%rdx), %xmm1, %xmm1
    vaddsd  (%rdx,%rbx), %xmm1, %xmm1
    mov     %rbx, %rax
    neg     %rax
    vaddsd  (%rdx,%rax), %xmm1, %xmm1
    vaddsd  (%rdx,%rsi), %xmm1, %xmm1
    mov     %rsi, %rax
    neg     %rax
    vaddsd  (%rdx,%rax), %xmm1, %xmm1

    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    lea     8(%r11,%rcx,8), %rdx
    vmovsd  %xmm0, (%rdx)

    inc     %rcx
    jmp     9006b

9007:
    inc     %r9
    jmp     9002b

9008:
    inc     %r8
    jmp     9001b

9009:
    .endm


heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp

    cmp     $1, %rdi
    jl      .Lret
    cmp     $3, %rsi
    jl      .Lret

    /* fill frame */
    mov     %rsi, -8(%rbp)              /* n */
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, -16(%rbp)             /* rowb = n*8 */
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, -24(%rbp)             /* planeb = n*n*8 */
    mov     %rdx, -32(%rbp)             /* A */
    mov     %rcx, -40(%rbp)             /* B */
    mov     %rdi, -48(%rbp)             /* tsteps */
    mov     %rsi, %rax
    sub     $2, %rax
    and     $-4, %rax
    mov     %rax, -56(%rbp)             /* vec_len */
    mov     %rsi, %rax
    sub     $1, %rax
    mov     %rax, -64(%rbp)             /* n-1 */

    vbroadcastsd .Lquarter(%rip), %ymm14
    vbroadcastsd .Leighth(%rip),  %ymm15

.Ltloop:
    /* half step 1: A -> B */
    SWEEP -32(%rbp), -40(%rbp)
    /* half step 2: B -> A */
    SWEEP -40(%rbp), -32(%rbp)

    decq    -48(%rbp)
    jnz     .Ltloop

    vzeroupper
.Lret:
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lquarter:
    .double 0.25
.Leighth:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
