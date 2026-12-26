/* jacobi2d.S - AVX2 implementation of 2D Jacobi stencil */
.section .rodata
    .align 32
c0_2:
    .double 0.2

.section .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to callee-saved registers */
    mov     %rdi, %rbx        /* tsteps */
    mov     %rsi, %r12        /* n */
    mov     %rdx, %r14        /* A base */
    mov     %rcx, %r15        /* B base */

    /* row_stride = n * 8 */
    lea     (%r12,%r12,4), %r13   /* r13 = n*5? Wait: n*8 = n*2*4? Better: lea (%r12,%r12,2), %r13; shl $3, %r13? 
                                     Actually lea (%r12,%r12,2) gives 3n. We need n*8. Use imul or lea with shift.
                                     Let's do: mov %r12, %r13; shl $3, %r13 */
    mov     %r12, %r13
    shl     $3, %r13                /* r13 = row_stride = n*8 */

    /* Broadcast 0.2 to ymm0 (and xmm0) */
    vmovsd  c0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Check tsteps */
    test    %rbx, %rbx
    jz      .L_end

.L_tsteps_loop:
    /* ============================================================
     * Sweep 1: B from A
     * ============================================================ */
    /* Initialize base pointers for i=1 */
    mov     %r14, %rax        /* center_A = A + row_stride */
    add     %r13, %rax
    mov     %r14, %rdx        /* up_A = A */
    mov     %r14, %rsi        /* down_A = A + 2*row_stride */
    add     %r13, %rsi
    add     %r13, %rsi
    mov     %r15, %rdi        /* center_B = B + row_stride */
    add     %r13, %rdi

    /* Compute last center_A base = A + (n-2)*row_stride */
    mov     %r14, %r10        /* r10 = last_center_A_base */
    mov     %r12, %r11
    sub     $2, %r11          /* n-2 */
    imul    %r13, %r11        /* (n-2)*row_stride */
    add     %r11, %r10

.L_i_loop1:
    /* Compute vec_count and rem_count for this row */
    mov     %r12, %r11
    sub     $2, %r11          /* interior_count = n-2 */
    mov     %r11, %r8
    shr     $2, %r8           /* vec_count = interior_count / 4 */
    and     $3, %r11          /* rem_count = interior_count % 4 */
    push    %r11              /* save rem_count on stack */
    mov     %r8, %rbp         /* rbp = vec_count (loop counter) */

    /* Set up running pointers for interior (j=1) */
    lea     8(%rax), %r8      /* center_A_ptr */
    lea     8(%rdx), %r9      /* up_A_ptr */
    lea     8(%rsi), %r11     /* down_A_ptr */
    lea     8(%rdi), %rcx     /* center_B_ptr */

    /* Vector loop: process 4 doubles per iteration */
.L_vec_loop1:
    vmovupd (%r8), %ymm1              /* center */
    vmovupd -8(%r8), %ymm2            /* left */
    vmovupd 8(%r8), %ymm3             /* right */
    vmovupd (%r9), %ymm4              /* up */
    vmovupd (%r11), %ymm5             /* down */

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1       /* multiply by 0.2 */

    vmovupd %ymm1, (%rcx)             /* store to B */

    add     $32, %r8                  /* advance pointers by 4*8 */
    add     $32, %r9
    add     $32, %r11
    add     $32, %rcx

    dec     %rbp
    jnz     .L_vec_loop1

    /* Scalar loop for remainder (1-3 elements) */
    pop     %rbp                      /* rbp = rem_count */
    test    %rbp, %rbp
    jz      .L_scalar_done1

.L_scalar_loop1:
    vmovsd  (%r8), %xmm1              /* center */
    vmovsd  -8(%r8), %xmm2            /* left */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%r8), %xmm2             /* right */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r9), %xmm2              /* up */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r11), %xmm2             /* down */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1       /* multiply by 0.2 */
    vmovsd  %xmm1, (%rcx)             /* store to B */

    add     $8, %r8
    add     $8, %r9
    add     $8, %r11
    add     $8, %rcx

    dec     %rbp
    jnz     .L_scalar_loop1

.L_scalar_done1:
    /* Advance base pointers to next row (i+1) */
    add     %r13, %rax
    add     %r13, %rdx
    add     %r13, %rsi
    add     %r13, %rdi

    /* Check if we processed all interior rows */
    cmp     %r10, %rax
    jle     .L_i_loop1

    /* ============================================================
     * Sweep 2: A from B
     * ============================================================ */
    /* Initialize base pointers for i=1 (swap A and B roles) */
    mov     %r15, %rax        /* center_B = B + row_stride */
    add     %r13, %rax
    mov     %r15, %rdx        /* up_B = B */
    mov     %r15, %rsi        /* down_B = B + 2*row_stride */
    add     %r13, %rsi
    add     %r13, %rsi
    mov     %r14, %rdi        /* center_A = A + row_stride (destination) */
    add     %r13, %rdi

    /* Compute last center_B base = B + (n-2)*row_stride */
    mov     %r15, %r10
    mov     %r12, %r11
    sub     $2, %r11
    imul    %r13, %r11
    add     %r11, %r10

.L_i_loop2:
    /* Compute vec_count and rem_count */
    mov     %r12, %r11
    sub     $2, %r11
    mov     %r11, %r8
    shr     $2, %r8
    and     $3, %r11
    push    %r11
    mov     %r8, %rbp

    /* Running pointers */
    lea     8(%rax), %r8      /* center_B_ptr */
    lea     8(%rdx), %r9      /* up_B_ptr */
    lea     8(%rsi), %r11     /* down_B_ptr */
    lea     8(%rdi), %rcx     /* center_A_ptr */

.L_vec_loop2:
    vmovupd (%r8), %ymm1
    vmovupd -8(%r8), %ymm2
    vmovupd 8(%r8), %ymm3
    vmovupd (%r9), %ymm4
    vmovupd (%r11), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rcx)

    add     $32, %r8
    add     $32, %r9
    add     $32, %r11
    add     $32, %rcx

    dec     %rbp
    jnz     .L_vec_loop2

    pop     %rbp
    test    %rbp, %rbp
    jz      .L_scalar_done2

.L_scalar_loop2:
    vmovsd  (%r8), %xmm1
    vmovsd  -8(%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r9), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r11), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)

    add     $8, %r8
    add     $8, %r9
    add     $8, %r11
    add     $8, %rcx

    dec     %rbp
    jnz     .L_scalar_loop2

.L_scalar_done2:
    /* Advance base pointers */
    add     %r13, %rax
    add     %r13, %rdx
    add     %r13, %rsi
    add     %r13, %rdi

    cmp     %r10, %rax
    jle     .L_i_loop2

    /* Next time step */
    dec     %rbx
    jnz     .L_tsteps_loop

.L_end:
    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
