    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .globl avg3_sweeps
    .type avg3_sweeps, @function
avg3_sweeps:
    /* rdi = w, rsi = reps, rdx = u, rcx = len */
    vbroadcastsd .LC_three(%rip), %ymm4

.Lround:
    /* First sweep: w[i] = (u[i-1] + u[i] + u[i+1]) / 3. */
    movq    $1, %r8                 /* i */
    movq    %rcx, %r9
    subq    $2, %r9                 /* number of interior elements */

    cmpq    $4, %r9
    jb      .Lw_tail

    .p2align 4
.Lw_vector:
    vmovupd -8(%rdx,%r8,8), %ymm0
    vmovupd  (%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8,8)

    addq    $4, %r8
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lw_vector

.Lw_tail:
    testq   %r9, %r9
    jz      .Lu_setup

    .p2align 4
.Lw_scalar:
    vmovsd  -8(%rdx,%r8,8), %xmm0
    vmovsd   (%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd   8(%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r8,8)

    incq    %r8
    decq    %r9
    jnz     .Lw_scalar

.Lu_setup:
    /* Second sweep: u[i] = (w[i-1] + w[i] + w[i+1]) / 3. */
    movq    $1, %r8
    movq    %rcx, %r9
    subq    $2, %r9

    cmpq    $4, %r9
    jb      .Lu_tail

    .p2align 4
.Lu_vector:
    vmovupd -8(%rdi,%r8,8), %ymm0
    vmovupd  (%rdi,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdi,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lu_vector

.Lu_tail:
    testq   %r9, %r9
    jz      .Lround_done

    .p2align 4
.Lu_scalar:
    vmovsd  -8(%rdi,%r8,8), %xmm0
    vmovsd   (%rdi,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd   8(%rdi,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    decq    %r9
    jnz     .Lu_scalar

.Lround_done:
    decq    %rsi
    jnz     .Lround

    vzeroupper
    ret
    .size avg3_sweeps, .-avg3_sweeps

    .section .note.GNU-stack,"",@progbits
