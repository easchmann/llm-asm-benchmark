/* jacobi1d: Apply tsteps 3-point Jacobi stencil updates */
    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* constant 1/3 */
    .section .rodata
    .align 32
.LC0:
    .double 0.3333333333333333333333333333333333

    .text

jacobi1d:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* keep stack 16-byte aligned for calls */

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B   */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13
    subq    $2, %r13            /* r13 = n-2 = count of interior points */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    xorl    %ebx, %ebx          /* step counter = 0 */

.Lstep_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* Pass 1: compute B from A */
    movq    %r14, %rdi          /* source = A */
    movq    %r15, %rsi          /* dest   = B */
    movq    %r13, %rdx          /* count = n-2 */
    call    .Lpass

    /* Pass 2: compute A from B */
    movq    %r15, %rdi          /* source = B */
    movq    %r14, %rsi          /* dest   = A */
    movq    %r13, %rdx          /* count = n-2 */
    call    .Lpass

    incq    %rbx
    jmp     .Lstep_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ------------------------------------------------------------------ */
/* .Lpass: one pass of the stencil                                     */
/* Input:  rdi = source array, rsi = dest array, rdx = count (n-2)     */
/* Updates dest[1..count] using source[0..count+1]                     */
/* Uses AVX/SSE2, caller-saved registers only.                         */
/* ------------------------------------------------------------------ */
.Lpass:
    /* rdx = count */
    movq    %rdx, %r8
    andl    $3, %r8d            /* remainder = count % 4 */
    shrq    $2, %rdx            /* full_chunks = count / 4 */
    movq    %rdx, %r11          /* save full_chunks */

    testq   %rdx, %rdx
    jz      .Lpass_tail

    /* AVX vector loop for groups of 4 */
    movq    %rdi, %rax          /* p_prev = &source[0]  (i-1) */
    leaq    8(%rdi), %rcx       /* p_curr = &source[1]  (i)   */
    leaq    16(%rdi), %r9       /* p_next = &source[2]  (i+1) */
    movq    %rsi, %r10          /* p_dst  = &dest[0]   (i)   */

    vbroadcastsd .LC0(%rip), %ymm15   /* ymm15 = [1/3,1/3,1/3,1/3] */

.Lpass_vec_loop:
    vmovupd (%rax), %ymm0       /* source[i-1 .. i+2] */
    vmovupd (%rcx), %ymm1       /* source[i   .. i+3] */
    vmovupd (%r9),  %ymm2       /* source[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)       /* dest[i..i+3] = ... */

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %r9
    addq    $32, %r10

    decq    %rdx
    jnz     .Lpass_vec_loop

.Lpass_tail:
    /* scalar tail for remaining elements */
    testl   %r8d, %r8d
    jz      .Lpass_done

    /* compute start index for tail: 1 + full_chunks*4 */
    movl    %r11d, %eax
    shll    $2, %eax
    addl    $1, %eax

    /* p_cur = source + start*8, p_dst = dest + start*8 */
    leaq    (%rdi,%rax,8), %rcx
    leaq    (%rsi,%rax,8), %r9

    movl    %r8d, %edx          /* loop counter = remainder */

.Lpass_tail_loop:
    vmovsd  -8(%rcx), %xmm0     /* source[i-1] */
    vaddsd  (%rcx), %xmm0, %xmm0
    vaddsd  8(%rcx), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)        /* dest[i] = ... */

    addq    $8, %rcx
    addq    $8, %r9
    decl    %edx
    jnz     .Lpass_tail_loop

.Lpass_done:
    ret

    .size jacobi1d, .-jacobi1d
