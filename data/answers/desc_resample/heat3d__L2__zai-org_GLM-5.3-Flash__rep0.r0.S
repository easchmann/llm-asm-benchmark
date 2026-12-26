/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * AVX implementation of the 3-D heat stencil.
 * Each time step performs two sweeps:
 *   sweep 1: B interior <- stencil(A)   (A boundaries read, never written)
 *   sweep 2: A interior <- stencil(B)   (B boundaries read, never written)
 * Per point:  dst = 0.25*src[i][j][k] + 0.125*(sum of the 6 neighbours)
 *
 * Register usage:
 *   rsi = n, rbx = plane stride (8*n^2), r8 = row stride (8*n),
 *   r9  = vector-loop byte limit (8n-40), r10 = n-1,
 *   r12 = src base, r15 = dst base (swapped every half step),
 *   r13 = src row pointer (i,j), r14 = dst row pointer (i,j),
 *   rbp = i counter, rcx = j counter,
 *   rdi/rdx = j-1 / i-1 row pointers (vector loop),
 *   rax = k byte offset (vector loop) / k index (scalar tail),
 *   r11 = scratch pointer,
 *   ymm12 = 0.25, ymm13 = 0.125
 */
    .text
    .p2align 4
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov  %rdx, %r12                 /* src base = A */
    mov  %rcx, %r15                 /* dst base = B */
    add  %rdi, %rdi                 /* total half-steps = 2*tsteps */

    vmovapd .Lc025(%rip), %ymm12    /* 0.25 in all lanes */
    vmovapd .Lc0125(%rip), %ymm13   /* 0.125 in all lanes */

.Lhalves:
    /* --- per-sweep (half-step) setup --- */
    mov  %rsi, %rbx
    imul %rsi, %rbx
    shl  $3, %rbx                   /* rbx = 8*n^2   (plane stride) */
    mov  %rsi, %r8
    shl  $3, %r8                    /* r8  = 8*n     (row stride)   */
    lea  -40(%r8), %r9              /* r9  = 8n - 40 (vector limit) */
    mov  %rsi, %r10
    sub  $1, %r10                   /* r10 = n - 1                  */

    lea  (%r12,%r8), %r13           /* r13 = src + row      */
    add  %rbx, %r13                 /*      + plane  -> (i=1,j=1)   */
    lea  (%r15,%r8), %r14
    add  %rbx, %r14                 /* r14 = dst row (i=1,j=1)      */

    mov  %rsi, %rbp
    sub  $2, %rbp                   /* i-loop count = n-2           */

.Li_loop:
    mov  %rsi, %rcx
    sub  $2, %rcx                   /* j-loop count = n-2           */

.Lj_loop:
    mov  %r13, %rdi
    sub  %r8, %rdi                  /* rdi = row j-1                */
    mov  %r13, %rdx
    sub  %rbx, %rdx                 /* rdx = plane i-1              */
    mov  $8, %rax                   /* rax = byte offset of k=1     */
    cmp  %r9, %rax
    jg   .Ltail                     /* no full vector block?        */

    /* ---- vectorized k loop: 4 lanes per iteration ---- */
.Lvec_loop:
    vmovupd (%r13,%rax), %ymm0      /* src[i][j][k .. k+3]          */
    vmovupd -8(%r13,%rax), %ymm1    /* src[i][j][k-1 .. k+2]        */
    vmovupd 8(%r13,%rax), %ymm2     /* src[i][j][k+1 .. k+4]        */
    vmovupd (%rdi,%rax), %ymm3      /* src[i][j-1][k .. k+3]        */
    lea    (%rdi,%r8,2), %r11       /* row j+1                      */
    vmovupd (%r11,%rax), %ymm4
    vmovupd (%rdx,%rax), %ymm5      /* plane i-1, row j             */
    lea    (%rdx,%rbx,2), %r11      /* plane i+1                    */
    vmovupd (%r11,%rax), %ymm6

    vaddpd %ymm2, %ymm1, %ymm7      /* k neighbours                 */
    vaddpd %ymm3, %ymm7, %ymm7      /* + j-1                        */
    vaddpd %ymm4, %ymm7, %ymm7      /* + j+1                        */
    vaddpd %ymm5, %ymm7, %ymm7      /* + i-1                        */
    vaddpd %ymm6, %ymm7, %ymm7      /* + i+1                        */
    vmulpd %ymm13, %ymm7, %ymm7     /* * 0.125                      */
    vmulpd %ymm12, %ymm0, %ymm0     /* center * 0.25                */
    vaddpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)      /* only lanes 1..n-2 stored     */

    add  $32, %rax
    cmp  %r9, %rax
    jle  .Lvec_loop

    /* ---- scalar tail: remaining k (at most 3) ---- */
.Ltail:
    shr  $3, %rax
    mov  %rax, %rdx                 /* rdx = first tail k           */
    jmp  .Ltail_cond
.Ltail_loop:
    lea    (%r13,%rdx,8), %r11      /* &src[i][j][k]                */
    vmovsd -8(%r11), %xmm0          /* A[i][j][k-1]                 */
    vaddsd 8(%r11), %xmm0, %xmm0    /* + A[i][j][k+1]               */
    vaddsd (%r11,%r8), %xmm0, %xmm0 /* + A[i][j+1][k]               */
    lea    (%r13,%rdx,8), %rdi
    sub    %r8, %rdi                /* &A[i][j-1][k]                */
    vaddsd (%rdi), %xmm0, %xmm0
    lea    (%r13,%rdx,8), %rdi
    add    %rbx, %rdi               /* &A[i+1][j][k]                */
    vaddsd (%rdi), %xmm0, %xmm0
    lea    (%r13,%rdx,8), %rdi
    sub    %rbx, %rdi               /* &A[i-1][j][k]                */
    vaddsd (%rdi), %xmm0, %xmm0

    vmulsd %xmm13, %xmm0, %xmm0     /* sum * 0.125                  */
    vmovsd (%r11), %xmm1            /* A[i][j][k]                   */
    vmulsd %xmm12, %xmm1, %xmm1     /* * 0.25                       */
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rdx,8)

    inc  %rdx
.Ltail_cond:
    cmp  %r10, %rdx
    jb   .Ltail_loop

    /* advance to next j row (both src and dst) */
.Lj_next:
    lea  (%r13,%r8), %r13
    lea  (%r14,%r8), %r14
    dec  %rcx
    jnz  .Lj_loop

    /* net plane advance: rows j advanced (n-2)*rowstride; add 2*rowstride == plane stride */
    lea  (%r13,%r8,2), %r13
    lea  (%r14,%r8,2), %r14
    dec  %rbp
    jnz  .Li_loop

    /* swap src <-> dst for the second half of the time step */
    mov  %r12, %rax
    mov  %r15, %r12
    mov  %rax, %r15

    dec  %rdi
    jnz  .Lhalves

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .section .rodata
    .p2align 5
.Lc025:  .double 0.25, 0.25, 0.25, 0.25
.Lc0125: .double 0.125, 0.125, 0.125, 0.125
