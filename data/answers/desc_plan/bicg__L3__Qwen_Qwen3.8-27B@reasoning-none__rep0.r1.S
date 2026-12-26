.section .text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Inputs:
       %rdi = m
       %rsi = n
       %rdx = A
       %rcx = s
       %r8  = q
       %r9  = p
       8(%rsp) = r  (after pushes, r is at 8+4*8=40(%rsp)? No, original stack pointer.
                     After 5 pushes, %rsp decreased by 40 bytes. Original r was at (%rsp_orig).
                     Now r is at 40(%rsp). */
    movq    40(%rsp), %rbp     /* %rbp = r */
    movq    %rdx, %r14         /* %r14 = A */
    movq    %rsi, %r15         /* %r15 = n */
    movq    %r8,  %r12         /* %r12 = q */
    movq    %r9,  %r13         /* %r13 = p */
    movq    %rcx, %rax         /* %rax = s */
    movq    %rdi, %r11         /* %r11 = m */

    /* Zero s[0..m-1] */
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r11, %rcx
    leaq    (%rax), %rdx

.Lzero:
    cmpq    $4, %rcx
    jl      .Lzero_t
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm0, 32(%rdx)
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Lzero

.Lzero_t:
    testq   %rcx, %rcx
    jz      .Lzero_d
    vmovupd %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lzero_t
.Lzero_d:

    /* Main loop */
    leaq    (%r14), %rdx       /* A row pointer */
    xorl    %ecx, %ecx         /* i = 0 */

.Louter:
    /* r_i */
    movsd   (%rbp,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm4

    vpxor   %ymm3, %ymm3, %ymm3   /* acc_q */

    leaq    (%rdx), %rsi            /* A row */
    leaq    (%r13), %r8             /* p */
    leaq    (%rax), %r9             /* s */
    movq    %r11, %r10              /* j count = m */

.Linner:
    cmpq    $4, %r10
    jl      .Linner_t
    vmovupd (%rsi), %ymm0
    vmovupd (%r8),  %ymm1
    vmovupd (%r9),  %ymm2

    vmulpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    vmulpd  %ymm4, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm2
    vmovupd %ymm2, (%r9)

    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    jmp     .Linner

.Linner_t:
    testq   %r10, %r10
    jz      .Linner_d

    vmovsd  (%rsi), %xmm0
    vmulsd  (%r8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm1

    vextractf128 $0, %ymm3, %xmm2
    addsd   %xmm0, %xmm2, %xmm2
    vinsertf128 $0, %xmm2, %ymm3, %ymm3

    vmovsd  (%r9), %xmm2
    addsd   %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jmp     .Linner_t
.Linner_d:

    /* Reduce ymm3 to scalar */
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    vshufpd $4, %xmm3, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm1, %xmm1

    vmovsd  %xmm1, (%r12,%rcx,8)

    /* Next row */
    addq    %r11, %rdx
    addq    $8, %r12
    addq    $8, %rbp
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size bicg, .-bicg
