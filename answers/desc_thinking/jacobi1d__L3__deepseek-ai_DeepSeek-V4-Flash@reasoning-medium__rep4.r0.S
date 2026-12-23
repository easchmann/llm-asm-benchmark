/* jacobi1d.S - x86-64 implementation of jacobi1d (AT&T syntax) */

    .section .rodata
    .align 8
.Lc_inv3:
    .double 0.3333333333333333333333333

    .text
    .globl jacobi1d
jacobi1d:
    /* Save callee-saved registers */
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to callee-saved / temp registers */
    mov     %rdi, %r15          /* tsteps */
    mov     %rsi, %rax          /* n */
    mov     %rdx, %r12          /* A */
    mov     %rcx, %r13          /* B */
    lea     -2(%rax), %r14      /* count = n-2 */

    /* Broadcast 1/3 into ymm6 */
    vbroadcastsd .Lc_inv3(%rip), %ymm6

    /* If tsteps <= 0, return */
    test    %r15, %r15
    jle     .Lend

.Lstep_loop:
    /* ------------------------------------------------------------
       First sub‑step:  B[i+1] = (A[i] + A[i+1] + A[i+2]) * (1/3)
       for i = 0 .. count-1   (i.e. original interior indices)
       ------------------------------------------------------------ */
    xor     %r8, %r8            /* i = 0 */
    mov     %r14, %r9
    sub     $4, %r9             /* r9 = count-4 */
    cmp     %r9, %r8
    jg      .Lscalar1_start     /* if count < 4, go straight to scalar */

.Lvector1_loop:
    vmovupd (%r12,%r8,8), %ymm0     /* A[i]   ... A[i+3]   */
    vmovupd 8(%r12,%r8,8), %ymm1    /* A[i+1] ... A[i+4]   */
    vmovupd 16(%r12,%r8,8), %ymm2   /* A[i+2] ... A[i+5]   */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r13,%r8,8)    /* store to B[i+1] ... B[i+4] */
    add     $4, %r8
    cmp     %r9, %r8
    jle     .Lvector1_loop

.Lscalar1_start:
    cmp     %r14, %r8
    jge     .Lafter_scalar1

.Lscalar1_loop:
    movsd   (%r12,%r8,8), %xmm0
    addsd   8(%r12,%r8,8), %xmm0
    addsd   16(%r12,%r8,8), %xmm0
    mulsd   .Lc_inv3(%rip), %xmm0
    movsd   %xmm0, 8(%r13,%r8,8)
    inc     %r8
    cmp     %r14, %r8
    jl      .Lscalar1_loop

.Lafter_scalar1:

    /* ------------------------------------------------------------
       Second sub‑step:  A[i+1] = (B[i] + B[i+1] + B[i+2]) * (1/3)
       for i = 0 .. count-1
       ------------------------------------------------------------ */
    xor     %r8, %r8            /* i = 0 */
    mov     %r14, %r9
    sub     $4, %r9
    cmp     %r9, %r8
    jg      .Lscalar2_start

.Lvector2_loop:
    vmovupd (%r13,%r8,8), %ymm0     /* B[i]   ... B[i+3]   */
    vmovupd 8(%r13,%r8,8), %ymm1    /* B[i+1] ... B[i+4]   */
    vmovupd 16(%r13,%r8,8), %ymm2   /* B[i+2] ... B[i+5]   */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r12,%r8,8)    /* store to A[i+1] ... A[i+4] */
    add     $4, %r8
    cmp     %r9, %r8
    jle     .Lvector2_loop

.Lscalar2_start:
    cmp     %r14, %r8
    jge     .Lafter_scalar2

.Lscalar2_loop:
    movsd   (%r13,%r8,8), %xmm0
    addsd   8(%r13,%r8,8), %xmm0
    addsd   16(%r13,%r8,8), %xmm0
    mulsd   .Lc_inv3(%rip), %xmm0
    movsd   %xmm0, 8(%r12,%r8,8)
    inc     %r8
    cmp     %r14, %r8
    jl      .Lscalar2_loop

.Lafter_scalar2:

    /* Decrement tsteps and loop if more remain */
    dec     %r15
    jne     .Lstep_loop

.Lend:
    /* Restore callee-saved registers and return */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .section .note.GNU-stack,"",@progbits
