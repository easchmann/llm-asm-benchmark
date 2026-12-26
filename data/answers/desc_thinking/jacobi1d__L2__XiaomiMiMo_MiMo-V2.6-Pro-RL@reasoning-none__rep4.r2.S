    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov    %rdi, %r8            /* tsteps */
    mov    %rsi, %r9            /* n */
    mov    %rdx, %r10           /* A */
    mov    %rcx, %r11           /* B */

    cmp    $1, %r8
    jl     .Ldone

    /* Load 1/3 constant into ymm7 and xmm7 */
    movabs $0x3FD5555555555555, %rax
    movq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7

    /* interior count = n-2 */
    mov    %r9, %rcx
    sub    $2, %rcx             /* rcx = n-2 */
    mov    %rcx, %r13           /* save interior count */

    /* number of 4-wide vector chunks = (n-2)/4 */
    mov    %rcx, %r12
    shr    $2, %r12             /* r12 = chunk count */

.Lstep_loop:
    /*------- B update: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3) -------*/
    test   %r12, %r12
    jz     .Lscalar_B

    mov    $1, %rax             /* i */
    mov    %r12, %r14           /* chunk counter */

.Lvec_B:
    /* rdi = A + i*8 */
    lea    (%r10,%rax,8), %rdi
    /* ymm0 = A[i-1 .. i+2] */
    vmovupd -8(%rdi), %ymm0
    /* ymm1 = A[i   .. i+3] */
    vmovupd  (%rdi), %ymm1
    /* ymm2 = A[i+1 .. i+4] */
    vmovupd  8(%rdi), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    /* store to B[i .. i+3] */
    lea    (%r11,%rax,8), %rdi
    vmovupd %ymm0, (%rdi)

    add    $4, %rax
    dec    %r14
    jnz    .Lvec_B

.Lscalar_B:
    /* Tail: process remaining interior points starting at i = 1 + 4*chunks */
    mov    %r12, %rax
    shl    $2, %rax
    inc    %rax                 /* i = 1 + 4*chunks */
    mov    %r13, %rbx           /* rbx = n-2 */
    cmp    %rbx, %rax
    jg     .LB_done

.Ltail_B:
    lea    (%r10,%rax,8), %rdi
    vmovsd  -8(%rdi), %xmm0
    vmovsd   (%rdi), %xmm1
    vmovsd   8(%rdi), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    lea    (%r11,%rax,8), %rdi
    vmovsd  %xmm0, (%rdi)
    inc    %rax
    cmp    %rbx, %rax
    jle    .Ltail_B

.LB_done:
    /*------- A update: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3) -------*/
    test   %r12, %r12
    jz     .Lscalar_A

    mov    $1, %rax             /* i */
    mov    %r12, %r14           /* chunk counter */

.Lvec_A:
    lea    (%r11,%rax,8), %rdi
    vmovupd -8(%rdi), %ymm0
    vmovupd  (%rdi), %ymm1
    vmovupd  8(%rdi), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    lea    (%r10,%rax,8), %rdi
    vmovupd %ymm0, (%rdi)

    add    $4, %rax
    dec    %r14
    jnz    .Lvec_A

.Lscalar_A:
    mov    %r12, %rax
    shl    $2, %rax
    inc    %rax
    mov    %r13, %rbx
    cmp    %rbx, %rax
    jg     .LA_done

.Ltail_A:
    lea    (%r11,%rax,8), %rdi
    vmovsd  -8(%rdi), %xmm0
    vmovsd   (%rdi), %xmm1
    vmovsd   8(%rdi), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    lea    (%r10,%rax,8), %rdi
    vmovsd  %xmm0, (%rdi)
    inc    %rax
    cmp    %rbx, %rax
    jle    .Ltail_A

.LA_done:
    dec    %r8                  /* tsteps-- */
    jnz    .Lstep_loop

.Ldone:
    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
