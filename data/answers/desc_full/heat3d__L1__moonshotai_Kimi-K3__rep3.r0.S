/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Per time step:
 *   B[i][j][k] = A[i][j][k] + 0.125*(A[i+1][j][k]-2c+A[i-1][j][k])
 *                           + 0.125*(A[i][j+1][k]-2c+A[i][j-1][k])
 *                           + 0.125*(A[i][j][k+1]-2c+A[i][j][k-1])
 *            = 0.25*A[i][j][k] + 0.125*(sum of the 6 neighbours)
 *   then the same expression with A and B swapped.
 *
 * Only 1 <= i,j,k <= n-2 are written; boundary values are never touched.
 * Element (i,j,k) lives at byte offset (i*n*n + j*n + k) * 8.
 *
 * Persistent registers:
 *   r12  time steps remaining
 *   r14  A
 *   r15  B
 *   rbx  n-2          (interior extent per dimension)
 *   rbp  n*8          (row stride, bytes)
 *   r13  -n*8
 *   rdi  n*n*8        (slice stride, bytes)
 *   rsi  -n*n*8
 *   r10  source array of the current pass
 *   r11  destination array of the current pass
 *   ymm6 = 0.125 in all lanes
 *   ymm7 = 0.25  in all lanes
 *
 * Scratch: rax, rcx, rdx, r8, r9, ymm0-ymm3.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* one full sweep  dst(i,j,k) = 0.25*src(i,j,k) + 0.125*sum6  */
.macro STENCIL_PASS
    movl    $1, %r8d                        /* i = 1 */
.Lpi\@:
    mov     %r8, %rax
    imul    %rdi, %rax                      /* i * n*n*8 */
    add     %rbp, %rax                      /* + 1 * n*8   (j = 1) */
    lea     8(%r10,%rax), %rcx              /* + k=1: &src[i][1][1] */
    lea     8(%r11,%rax), %rdx              /*        &dst[i][1][1] */
    mov     %rcx, %rax                      /* rax = src row pointer */
    mov     %rbx, %r9                       /* j loop: n-2 rows */
.Lpj\@:
    mov     %rbx, %rcx                      /* k loop: n-2 elements */
.Lpkv\@:
    cmp     $4, %rcx
    jb      .Lpks\@
    /* ---- 4-wide vector body ---- */
    vmovupd (%rax), %ymm0                   /* centre */
    vmovupd 8(%rax), %ymm1                  /* k+1 */
    vaddpd  -8(%rax), %ymm1, %ymm1          /* (k+1) + (k-1) */
    vmovupd (%rax,%rbp,1), %ymm2            /* j+1 */
    vaddpd  (%rax,%r13,1), %ymm2, %ymm2     /* (j+1) + (j-1) */
    vmovupd (%rax,%rdi,1), %ymm3            /* i+1 */
    vaddpd  (%rax,%rsi,1), %ymm3, %ymm3     /* (i+1) + (i-1) */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1             /* sum of 6 neighbours */
    vmulpd  %ymm6, %ymm1, %ymm1             /* * 0.125 */
    vmulpd  %ymm7, %ymm0, %ymm0             /* centre * 0.25 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lpkv\@
.Lpks\@:
    test    %rcx, %rcx
    jz      .Lpkd\@
    /* ---- scalar tail ---- */
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rax), %xmm1
    vaddsd  -8(%rax), %xmm1, %xmm1
    vmovsd  (%rax,%rbp,1), %xmm2
    vaddsd  (%rax,%r13,1), %xmm2, %xmm2
    vmovsd  (%rax,%rdi,1), %xmm3
    vaddsd  (%rax,%rsi,1), %xmm3, %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jmp     .Lpks\@
.Lpkd\@:
    /*
     * The k loop advanced both pointers by (n-2)*8 bytes; moving to
     * the k=1 element of the next row needs n*8 - (n-2)*8 = 16 more.
     */
    add     $16, %rax
    add     $16, %rdx
    dec     %r9
    jnz     .Lpj\@
    inc     %r8
    cmp     %rbx, %r8                       /* i <= n-2 ? */
    jle     .Lpi\@
.endm

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r14                      /* A */
    mov     %rcx, %r15                      /* B */
    mov     %rdi, %r12                      /* tsteps */

    lea     -2(%rsi), %rbx                  /* n - 2 */
    mov     %rsi, %rbp
    shl     $3, %rbp                        /* row stride  = n*8   */
    mov     %rsi, %rdi
    imul    %rsi, %rdi
    shl     $3, %rdi                        /* slice stride= n*n*8 */
    mov     %rbp, %r13
    neg     %r13                            /* -n*8          */
    mov     %rdi, %rsi
    neg     %rsi                            /* -n*n*8        */

    vbroadcastsd .Lconst0125(%rip), %ymm6
    vbroadcastsd .Lconst025(%rip), %ymm7

.Ltimestep:
    /* pass 1: A -> B */
    mov     %r14, %r10
    mov     %r15, %r11
    STENCIL_PASS
    /* pass 2: B -> A */
    mov     %r15, %r10
    mov     %r14, %r11
    STENCIL_PASS

    dec     %r12
    jnz     .Ltimestep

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
    .align 8
.Lconst0125:
    .double 0.125
.Lconst025:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
