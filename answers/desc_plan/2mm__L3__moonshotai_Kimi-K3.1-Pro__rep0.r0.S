    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    /* Local slots:
       -48:  A             -56:  B
       -64:  C             -72:  D
       -80:  alpha         -88:  beta
       -96:  8*nk         -104:  8*nj
       -112: 8*nl
    */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* tmp */

    movq    %r9, -48(%rbp)
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)

    vmovsd  %xmm0, -80(%rbp)
    vmovsd  %xmm1, -88(%rbp)

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, -96(%rbp)

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, -104(%rbp)

    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, -112(%rbp)

    /* Phase 1:
       tmp[i,j] = sum_k ((alpha * A[i,k]) * B[k,j]). */
    movq    %r12, %rdi              /* remaining i rows */
    movq    -48(%rbp), %r8          /* current A row */
    movq    %rbx, %r9               /* current tmp row */

.Lphase1_i:
    /* Zero the current tmp row. */
    movq    %r9, %rax
    movq    %r13, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0

.Lzero_vector:
    cmpq    $4, %rcx
    jb      .Lzero_tail
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lzero_vector

.Lzero_tail:
    testq   %rcx, %rcx
    jz      .Lzero_done

.Lzero_tail_loop:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzero_tail_loop

.Lzero_done:
    movq    %r14, %rsi              /* remaining k values */
    movq    -56(%rbp), %r10         /* current B row */
    movq    %r8, %r11               /* address of A[i,k] */

.Lphase1_k:
    vmovsd  -80(%rbp), %xmm0
    vmulsd  (%r11), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r9, %rax               /* tmp element/vector pointer */
    movq    %r10, %rdx              /* B element/vector pointer */
    movq    %r13, %rcx              /* remaining j elements */

.Lphase1_j_vector:
    cmpq    $4, %rcx
    jb      .Lphase1_j_tail
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lphase1_j_vector

.Lphase1_j_tail:
    testq   %rcx, %rcx
    jz      .Lphase1_k_done

.Lphase1_j_tail_loop:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lphase1_j_tail_loop

.Lphase1_k_done:
    addq    $8, %r11
    addq    -104(%rbp), %r10
    decq    %rsi
    jnz     .Lphase1_k

    addq    -96(%rbp), %r8
    addq    -104(%rbp), %r9
    decq    %rdi
    jnz     .Lphase1_i

    /* Phase 2:
       D[i,l] = beta*D[i,l] + sum_j (tmp[i,j] * C[j,l]). */
    vbroadcastsd -88(%rbp), %ymm15
    movq    %r12, %rdi              /* remaining i rows */
    movq    %rbx, %r8               /* current tmp row */
    movq    -72(%rbp), %r9          /* current D row */

.Lphase2_i:
    /* Scale the entire D row before accumulating into it. */
    movq    %r9, %rax
    movq    %r15, %rcx

.Lscale_vector:
    cmpq    $4, %rcx
    jb      .Lscale_tail
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lscale_vector

.Lscale_tail:
    testq   %rcx, %rcx
    jz      .Lscale_done

.Lscale_tail_loop:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_tail_loop

.Lscale_done:
    movq    %r13, %rsi              /* remaining j values */
    movq    -64(%rbp), %r10         /* current C row */
    movq    %r8, %r11               /* address of tmp[i,j] */

.Lphase2_j:
    vbroadcastsd (%r11), %ymm0

    movq    %r9, %rax               /* D element/vector pointer */
    movq    %r10, %rdx              /* C element/vector pointer */
    movq    %r15, %rcx              /* remaining l elements */

.Lphase2_l_vector:
    cmpq    $4, %rcx
    jb      .Lphase2_l_tail
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lphase2_l_vector

.Lphase2_l_tail:
    testq   %rcx, %rcx
    jz      .Lphase2_j_done

.Lphase2_l_tail_loop:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lphase2_l_tail_loop

.Lphase2_j_done:
    addq    $8, %r11
    addq    -112(%rbp), %r10
    decq    %rsi
    jnz     .Lphase2_j

    addq    -104(%rbp), %r8
    addq    -112(%rbp), %r9
    decq    %rdi
    jnz     .Lphase2_i

    vzeroupper
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
