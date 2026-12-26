.section .rodata
.align 32
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers and set up frame */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp               /* local storage (keeps 16-byte alignment) */

    /* Save arguments in callee-saved registers */
    mov     %rdi, %r12              /* tsteps */
    mov     %rsi, %r13              /* n */
    mov     %rdx, %r15              /* src = A */
    mov     %rcx, %rbx              /* dst = B */

    /* Compute n2 = n*n */
    mov     %r13, %rax
    imul    %r13, %rax
    mov     %rax, %r14              /* n2 */

    /* Load constants into YMM registers */
    vmovapd c_0_25(%rip), %ymm14    /* 0.25 */
    vmovapd c_0_125(%rip), %ymm15   /* 0.125 */

    /* ==================== Time-step loop ==================== */
.L_tstep_loop:
    /* Two sub-steps per time step */
    movq    $2, -8(%rbp)            /* sub-step counter */

.L_substep_loop:
    /* -------------------- i loop -------------------- */
    mov     $1, %r8                 /* i = 1 */

.L_i_loop:
    /* if (i >= n-1) break */
    mov     %r13, %rax
    dec     %rax
    cmp     %r8, %rax
    jge     .L_i_loop_end

    /* base_i = src + i * n2 * 8 */
    mov     %r8, %rax
    imul    %r14, %rax
    lea     (%r15,%rax,8), %r11     /* %r11 = base_i */

    /* -------------------- j loop -------------------- */
    mov     $1, %r9                 /* j = 1 */

.L_j_loop:
    /* if (j >= n-1) break */
    mov     %r13, %rax
    dec     %rax
    cmp     %r9, %rax
    jge     .L_j_loop_end

    /* base = base_i + j * n * 8 */
    mov     %r9, %rax
    imul    %r13, %rax
    lea     (%r11,%rax,8), %rcx     /* %rcx = center plane base */

    /* Compute neighbor plane bases */
    mov     %r13, %rax
    shl     $3, %rax                /* %rax = n*8 */
    mov     %r14, %r10
    shl     $3, %r10                /* %r10 = n2*8 */

    mov     %rcx, %rsi
    sub     %rax, %rsi              /* %rsi = j-1 plane base */
    mov     %rcx, %rdi
    add     %rax, %rdi              /* %rdi = j+1 plane base */
    mov     %rcx, %rax
    sub     %r10, %rax              /* %rax = i-1 plane base */
    mov     %rcx, %rdx
    add     %r10, %rdx              /* %rdx = i+1 plane base */

    /* Save i-1 base for later use in vector/scalar loops */
    mov     %rax, -16(%rbp)

    /* dst_base = dst + (base - src) */
    push    %r8                     /* save i */
    mov     %rcx, %r8
    sub     %r15, %r8
    add     %rbx, %r8               /* %r8 = dst_base */

    /* ==================== Vectorized k loop ==================== */
    mov     $1, %r10                /* k = 1 */

.L_vector_loop:
    /* Check k <= n-5 */
    mov     %r13, %rax
    sub     $5, %rax
    cmp     %r10, %rax
    jl      .L_vector_loop_end

    /* Restore i-1 base into %rax */
    mov     -16(%rbp), %rax

    /* Load 7 vectors: left, center, right, down, up, back, front */
    vmovupd -8(%rcx,%r10,8), %ymm0      /* left   (k-1) */
    vmovupd (%rcx,%r10,8), %ymm1        /* center (k)   */
    vmovupd 8(%rcx,%r10,8), %ymm2       /* right  (k+1) */
    vmovupd (%rsi,%r10,8), %ymm3        /* down   (j-1) */
    vmovupd (%rdi,%r10,8), %ymm4        /* up     (j+1) */
    vmovupd (%rax,%r10,8), %ymm5        /* back   (i-1) */
    vmovupd (%rdx,%r10,8), %ymm6        /* front  (i+1) */

    /* Compute stencil: sum = left+right+down+up+back+front */
    vaddpd  %ymm2, %ymm0, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7

    /* result = center*0.25 + sum*0.125 */
    vmulpd  %ymm14, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%r8,%r10,8)

    add     $4, %r10                /* k += 4 */
    jmp     .L_vector_loop

.L_vector_loop_end:
    /* ==================== Scalar cleanup loop ==================== */
    /* Restore i-1 base for scalar loop */
    mov     -16(%rbp), %rax

.L_scalar_loop:
    /* Check k <= n-2 */
    mov     %r13, %r11
    sub     $2, %r11
    cmp     %r10, %r11
    jl      .L_scalar_loop_end

    vmovsd  -8(%rcx,%r10,8), %xmm0
    vmovsd  (%rcx,%r10,8), %xmm1
    vmovsd  8(%rcx,%r10,8), %xmm2
    vmovsd  (%rsi,%r10,8), %xmm3
    vmovsd  (%rdi,%r10,8), %xmm4
    vmovsd  (%rax,%r10,8), %xmm5
    vmovsd  (%rdx,%r10,8), %xmm6

    vaddsd  %xmm2, %xmm0, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7

    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1

    vmovsd  %xmm1, (%r8,%r10,8)

    inc     %r10
    jmp     .L_scalar_loop

.L_scalar_loop_end:
    pop     %r8                     /* restore i */

    inc     %r9
    jmp     .L_j_loop

.L_j_loop_end:
    inc     %r8
    jmp     .L_i_loop

.L_i_loop_end:
    /* Swap src and dst for next sub-step */
    xchg    %r15, %rbx
    /* Decrement sub-step counter */
    decq    -8(%rbp)
    jnz     .L_substep_loop

    /* Decrement time-step counter */
    dec     %r12
    jnz     .L_tstep_loop

    /* ==================== Epilogue ==================== */
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
