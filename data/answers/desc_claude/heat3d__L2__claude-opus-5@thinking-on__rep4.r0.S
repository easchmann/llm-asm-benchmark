/* heat3d: 3-D explicit heat-equation stencil (PolyBench style)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each step:
 *   B[i][j][k] = 0.125*((A[i+1][j][k]-2*A[i][j][k])+A[i-1][j][k])
 *              + 0.125*((A[i][j+1][k]-2*A[i][j][k])+A[i][j-1][k])
 *              + 0.125*((A[i][j][k+1]-2*A[i][j][k])+A[i][j][k-1])
 *              + A[i][j][k]
 * then the same from B back into A.  Only 1<=i,j,k<=n-2 are written.
 *
 * Note on rounding: scaling by 0.125 is exact (power of two), so
 *   ((0.125*ti + 0.125*tj) + 0.125*tk) + c  ==  0.125*((ti+tj)+tk) + c
 * bit for bit; the latter (cheaper) form is used.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* ---------------------------------------------------------------- *
 * One half-step: src = %r8, dst = %r9
 *
 * invariant registers:
 *   %rbx = strj  = n*8
 *   %r11 = stri  = n*n*8
 *   %r14 = -stri
 *   %r15 = -strj
 *   %r12 = cnt   = n-2        (trip count of i, j and k loops)
 *   %ymm15 = { 0.125 x 4 }
 *   24(%rsp) = (n*n + n + 1)*8   offset of element (1,1,1)
 *   32(%rsp) = stri - cnt*strj   i-advance after inner j loop
 *
 * clobbers: %rax %rcx %rdx %rsi %rdi %r10 %r13 %rbp %ymm0-%ymm4
 * ---------------------------------------------------------------- */
.macro STEP tag
    mov     24(%rsp), %rsi
    lea     (%r8,%rsi), %rdx            /* src + (1,1,1) */
    lea     (%r9,%rsi), %rdi            /* dst + (1,1,1) */
    mov     %r12, %r13                  /* i counter */
.L\tag\()_i:
    mov     %r12, %rbp                  /* j counter */
.L\tag\()_j:
    mov     %rdx, %rax                  /* src row pointer, k = 1 */
    mov     %rdi, %r10                  /* dst row pointer, k = 1 */
    mov     %r12, %rcx                  /* k remaining */
    cmp     $4, %rcx
    jl      .L\tag\()_tail

    /* ---- 4 doubles at a time ---- */
.L\tag\()_v:
    vmovupd (%rax), %ymm0               /* c                      */
    vaddpd  %ymm0, %ymm0, %ymm1         /* 2c                     */

    vmovupd (%rax,%r11,1), %ymm2        /* A[i+1][j][k]           */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%r14,1), %ymm2, %ymm2 /* + A[i-1][j][k] = ti    */

    vmovupd (%rax,%rbx,1), %ymm3        /* A[i][j+1][k]           */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rax,%r15,1), %ymm3, %ymm3 /* + A[i][j-1][k] = tj    */

    vmovupd 8(%rax), %ymm4              /* A[i][j][k+1]           */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax), %ymm4, %ymm4      /* + A[i][j][k-1] = tk    */

    vaddpd  %ymm3, %ymm2, %ymm2         /* ti + tj                */
    vaddpd  %ymm4, %ymm2, %ymm2         /* + tk                   */
    vmulpd  %ymm15, %ymm2, %ymm2        /* * 0.125                */
    vaddpd  %ymm0, %ymm2, %ymm2         /* + c                    */
    vmovupd %ymm2, (%r10)

    add     $32, %rax
    add     $32, %r10
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .L\tag\()_v

.L\tag\()_tail:
    test    %rcx, %rcx
    jz      .L\tag\()_jend
    /* ---- scalar remainder (0..3 elements) ---- */
.L\tag\()_t:
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%rax,%r11,1), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%r14,1), %xmm2, %xmm2

    vmovsd  (%rax,%rbx,1), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rax,%r15,1), %xmm3, %xmm3

    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)

    add     $8, %rax
    add     $8, %r10
    dec     %rcx
    jnz     .L\tag\()_t

.L\tag\()_jend:
    add     %rbx, %rdx                  /* next j row */
    add     %rbx, %rdi
    dec     %rbp
    jnz     .L\tag\()_j

    mov     32(%rsp), %rsi              /* stri - cnt*strj */
    add     %rsi, %rdx
    add     %rsi, %rdi
    dec     %r13
    jnz     .L\tag\()_i
.endm

/* ---------------------------------------------------------------- */

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    mov     %rdx, 0(%rsp)               /* A       */
    mov     %rcx, 8(%rsp)               /* B       */
    mov     %rdi, 16(%rsp)              /* tsteps  */

    lea     0(,%rsi,8), %rbx            /* strj = n*8          */
    mov     %rsi, %rax
    imul    %rsi, %rax
    lea     0(,%rax,8), %r11            /* stri = n*n*8        */
    mov     %r11, %r14
    neg     %r14                        /* -stri               */
    mov     %rbx, %r15
    neg     %r15                        /* -strj               */

    mov     %rsi, %r12
    sub     $2, %r12                    /* cnt = n-2  (>= 1)   */

    lea     8(%r11,%rbx), %rax          /* (n*n + n + 1)*8     */
    mov     %rax, 24(%rsp)

    mov     %r12, %rax
    imul    %rbx, %rax                  /* cnt*strj            */
    mov     %r11, %rcx
    sub     %rax, %rcx                  /* stri - cnt*strj     */
    mov     %rcx, 32(%rsp)

    vbroadcastsd .Lc_eighth(%rip), %ymm15

.Ltloop:
    mov     0(%rsp), %r8                /* src = A */
    mov     8(%rsp), %r9                /* dst = B */
    STEP    pa

    mov     8(%rsp), %r8                /* src = B */
    mov     0(%rsp), %r9                /* dst = A */
    STEP    pb

    mov     16(%rsp), %rax
    dec     %rax
    mov     %rax, 16(%rsp)
    jnz     .Ltloop

    vzeroupper
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.Lc_eighth:
    .quad   0x3FC0000000000000          /* 0.125 */

    .section .note.GNU-stack,"",@progbits
