.section .rodata
.align 16
.LC0:
    .double 0.125
.LC1:
    .double 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
.cfi_startproc
    /* Save callee-saved registers */
    pushq   %rbx
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_offset %r15, -56

    /* Arguments:
     *   rdi = tsteps
     *   rsi = n
     *   rdx = A
     *   rcx = B
     */
    movq    %rdi, %r12            /* r12 = tsteps */
    movq    %rsi, %r13            /* r13 = n */
    movq    %rdx, %r14            /* r14 = src (initially A) */
    movq    %rcx, %r15            /* r15 = dst (initially B) */

    /* Load constants into vector registers */
    vbroadcastsd  .LC0(%rip), %ymm0       /* ymm0 = 0.125 */
    vbroadcastsd  .LC1(%rip), %ymm1       /* ymm1 = 0.25 */

    /* Compute strides: stride_j = n*8, stride_i = n*n*8 */
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r11            /* r11 = stride_j */

    movq    %r13, %rax
    imulq   %r13, %rax            /* n*n */
    shlq    $3, %rax
    movq    %rax, %r9             /* r9 = stride_i */

    /* ========== Time-step loop ========== */
.loop_t:
    /* ----- i loop (1 .. n-2) ----- */
    movq    $1, %rbx              /* i = 1 */
.loop_i:
    movq    %r13, %rax
    subq    $1, %rax              /* n-1 */
    cmpq    %rax, %rbx
    jge     .loop_i_end           /* if i >= n-1 exit */

    /* ----- j loop (1 .. n-2) ----- */
    movq    $1, %rbp              /* j = 1 */
.loop_j:
    movq    %r13, %rax
    subq    $1, %rax              /* n-1 */
    cmpq    %rax, %rbp
    jge     .loop_j_end           /* if j >= n-1 exit */

    /* Base offset for this (i,j): i*stride_i + j*stride_j */
    movq    %rbx, %rax
    imulq   %r9, %rax             /* i * stride_i */
    movq    %rbp, %rcx
    imulq   %r11, %rcx            /* j * stride_j */
    addq    %rcx, %rax            /* byte offset in rax */

    leaq    (%r14,%rax), %rsi     /* src_base = src + offset */
    leaq    (%r15,%rax), %rdi     /* dst_base = dst + offset */

    /* Precompute down_base = src_base - stride_j */
    movq    %rsi, %r10
    subq    %r11, %r10            /* r10 = down_base */

    /* ----- k loop vectorized (step 4) ----- */
    movq    $1, %r8               /* k = 1 */
    movq    %r13, %rcx
    subq    $5, %rcx              /* n-5 */
    cmpq    %rcx, %r8
    jg      .loop_k_scalar        /* skip if n < 6 */

.loop_k_vec:
    /* Load center, left, right from src_base */
    vmovupd (%rsi,%r8,8), %ymm2           /* center */
    vmovupd -8(%rsi,%r8,8), %ymm3         /* left */
    vmovupd 8(%rsi,%r8,8), %ymm4          /* right */

    /* Load down from down_base */
    vmovupd (%r10,%r8,8), %ymm5           /* down */

    /* Load up: src_base + stride_j */
    leaq    (%rsi,%r11), %rdx
    vmovupd (%rdx,%r8,8), %ymm6           /* up */

    /* Load back: src_base - stride_i */
    movq    %rsi, %rcx
    subq    %r9, %rcx
    vmovupd (%rcx,%r8,8), %ymm7           /* back */

    /* Load front: src_base + stride_i */
    leaq    (%rsi,%r9), %rdx
    vmovupd (%rdx,%r8,8), %ymm8           /* front */

    /* Compute:
     *   tmp = center * 0.25
     *       + (left+right+down+up+back+front) * 0.125
     */
    vmulpd  %ymm1, %ymm2, %ymm9           /* center * 0.25 */

    vaddpd  %ymm4, %ymm3, %ymm10          /* left + right */
    vaddpd  %ymm6, %ymm5, %ymm10          /* + down + up */
    vaddpd  %ymm8, %ymm7, %ymm10          /* + back + front */
    vmulpd  %ymm0, %ymm10, %ymm10         /* * 0.125 */
    vaddpd  %ymm10, %ymm9, %ymm9          /* + center*0.25 */

    /* Store result */
    vmovupd %ymm9, (%rdi,%r8,8)

    /* Next k */
    addq    $4, %r8
    cmpq    %rcx, %r8
    jle     .loop_k_vec

    /* ----- k loop scalar cleanup ----- */
.loop_k_scalar:
    movq    %r13, %rcx
    subq    $2, %rcx              /* n-2 (max interior k) */
    cmpq    %rcx, %r8
    jg      .loop_k_scalar_end

.loop_k_scalar_body:
    /* Load scalars */
    vmovsd  (%rsi,%r8,8), %xmm2           /* center */
    vmovsd  -8(%rsi,%r8,8), %xmm3         /* left */
    vmovsd  8(%rsi,%r8,8), %xmm4          /* right */

    vmovsd  (%r10,%r8,8), %xmm5           /* down */

    leaq    (%rsi,%r11), %rdx
    vmovsd  (%rdx,%r8,8), %xmm6           /* up */

    movq    %rsi, %rdx
    subq    %r9, %rdx
    vmovsd  (%rdx,%r8,8), %xmm7           /* back */

    leaq    (%rsi,%r9), %rdx
    vmovsd  (%rdx,%r8,8), %xmm8           /* front */

    /* Compute scalar */
    vmulsd  %xmm1, %xmm2, %xmm9           /* center * 0.25 */
    vaddsd  %xmm4, %xmm3, %xmm10
    vaddsd  %xmm6, %xmm5, %xmm10
    vaddsd  %xmm8, %xmm7, %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10         /* * 0.125 */
    vaddsd  %xmm10, %xmm9, %xmm9

    /* Store */
    vmovsd  %xmm9, (%rdi,%r8,8)

    incq    %r8
    cmpq    %rcx, %r8
    jle     .loop_k_scalar_body

.loop_k_scalar_end:
    /* Next j */
    incq    %rbp
    jmp     .loop_j

.loop_j_end:
    /* Next i */
    incq    %rbx
    jmp     .loop_i

.loop_i_end:
    /* Swap src and dst for next time step */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    /* Decrement tsteps and loop */
    decq    %r12
    jnz     .loop_t

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.cfi_endproc
.size heat3d, .-heat3d
