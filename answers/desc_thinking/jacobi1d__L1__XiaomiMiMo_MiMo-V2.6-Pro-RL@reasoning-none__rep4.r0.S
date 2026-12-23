    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* Argument setup */
    movq    %rcx, %r11          /* r11 = B */
    movq    %rdx, %r10          /* r10 = A */
    /* rdi = tsteps, rsi = n */

    /* Pre-computations */
    leaq    -1(%rsi), %r9       /* r9 = n-1 */
    leaq    -2(%rsi), %r8       /* r8 = n-2 (last valid index) */
    movl    $1, %ecx            /* ecx = 1 (start index) */

    /* Constants */
    vmovsd  .LC0(%rip), %xmm7   /* 3.0 */

    /* We iterate over valid indices i = 1 .. n-2 */
    /* Loop over tsteps */
.L_tstep_loop:
    testq   %rdi, %rdi
    jle     .L_done

    /* -- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -- */
    movl    $1, %ecx            /* i = 1 */
    vzeroupper

.L_p1_loop:
    cmpq    %r8, %rcx           /* if i > n-2, end of loop */
    jg      .L_p1_done

    /* Unrolled by 4 */
    /* Check if remaining >= 4 */
    movq    %r8, %rax
    subq    %rcx, %rax
    cmpq    $3, %rax
    jl      .L_p1_tail

    /* SIMD Block of 4 */
    vmovupd -8(%r10,%rcx,8), %ymm0   /* Load A[i-1] .. A[i+2] */
    vmovupd  (%r10,%rcx,8), %ymm1   /* Load A[i] .. A[i+3] */
    vmovupd  8(%r10,%rcx,8), %ymm2   /* Load A[i+1] .. A[i+4] */

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm7, %ymm3, %ymm3      /* Divide by 3.0 (Note: SSE div is slow, but strict FP required) */
    
    vmovupd %ymm3,  (%r11,%rcx,8)    /* Store B[i] .. B[i+3] */

    addq    $4, %rcx
    jmp     .L_p1_loop

.L_p1_tail:
    /* Scalar tail */
    cmpq    %r8, %rcx
    jg      .L_p1_done

    vmovsd  -8(%r10,%rcx,8), %xmm0
    vaddsd   (%r10,%rcx,8), %xmm0, %xmm0
    vaddsd   8(%r10,%rcx,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_p1_tail

.L_p1_done:
    /* -- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -- */
    movl    $1, %ecx

.L_p2_loop:
    cmpq    %r8, %rcx
    jg      .L_p2_done

    movq    %r8, %rax
    subq    %rcx, %rax
    cmpq    $3, %rax
    jl      .L_p2_tail

    vmovupd -8(%r11,%rcx,8), %ymm0
    vmovupd  (%r11,%rcx,8), %ymm1
    vmovupd  8(%r11,%rcx,8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm7, %ymm3, %ymm3

    vmovupd %ymm3, (%r10,%rcx,8)

    addq    $4, %rcx
    jmp     .L_p2_loop

.L_p2_tail:
    cmpq    %r8, %rcx
    jg      .L_p2_done

    vmovsd  -8(%r11,%rcx,8), %xmm0
    vaddsd   (%r11,%rcx,8), %xmm0, %xmm0
    vaddsd   8(%r11,%rcx,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)
    incq    %rcx
    jmp     .L_p2_tail

.L_p2_done:
    decq    %rdi
    jmp     .L_tstep_loop

.L_done:
    vzeroupper
    retq

    .section .rodata
.LC0:
    .double 3.0
