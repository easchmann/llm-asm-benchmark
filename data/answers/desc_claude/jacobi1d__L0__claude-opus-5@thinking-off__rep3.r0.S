    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret
    cmpq    $3, %rsi
    jl      .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r14              /* tsteps */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r11              /* A */
    movq    %rcx, %r12              /* B */

    leaq    -1(%r13), %rbp          /* count = n-2 interior elements */
    decq    %rbp                    /* rbp = n-2 */

    /* broadcast 1/3 */
    vbroadcastsd .Lthird(%rip), %ymm15

.Ltloop:
    /* ---- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---- */
    movq    %r11, %rdi              /* src = A */
    movq    %r12, %rsi              /* dst = B */
    call_pass1:
    movq    $1, %rax                /* i = 1 */
    movq    %rbp, %rbx              /* remaining = n-2 */

    cmpq    $4, %rbx
    jl      .Lp1_tail

    movq    %rbx, %rcx
    andq    $-4, %rcx               /* vector count */
    addq    $1, %rcx                /* end index exclusive for vector part */
.Lp1_vec:
    vmovupd -8(%rdi,%rax,8), %ymm0  /* A[i-1..i+2] */
    vmovupd (%rdi,%rax,8), %ymm1    /* A[i..i+3]   */
    vmovupd 8(%rdi,%rax,8), %ymm2   /* A[i+1..i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lp1_vec

.Lp1_tail:
    leaq    -1(%r13), %rcx          /* n-1 */
    cmpq    %rcx, %rax
    jge     .Lp1_done
.Lp1_s:
    vmovsd  -8(%rdi,%rax,8), %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lp1_s
.Lp1_done:

    /* ---- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---- */
    movq    %r12, %rdi              /* src = B */
    movq    %r11, %rsi              /* dst = A */
    movq    $1, %rax
    movq    %rbp, %rbx

    cmpq    $4, %rbx
    jl      .Lp2_tail

    movq    %rbx, %rcx
    andq    $-4, %rcx
    addq    $1, %rcx
.Lp2_vec:
    vmovupd -8(%rdi,%rax,8), %ymm0
    vmovupd (%rdi,%rax,8), %ymm1
    vmovupd 8(%rdi,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lp2_vec

.Lp2_tail:
    leaq    -1(%r13), %rcx
    cmpq    %rcx, %rax
    jge     .Lp2_done
.Lp2_s:
    vmovsd  -8(%rdi,%rax,8), %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lp2_s
.Lp2_done:

    decq    %r14
    jg      .Ltloop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthird:
    .quad   0x3FD5555555555555      /* 0x1.5555555555555p-2 == 1.0/3.0 */
    .section .note.GNU-stack,"",@progbits
