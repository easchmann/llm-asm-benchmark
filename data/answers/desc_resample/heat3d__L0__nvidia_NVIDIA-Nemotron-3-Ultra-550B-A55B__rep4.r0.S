.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    mov     %rdi, %r12            /* tsteps */
    mov     %rsi, %rbx            /* n */
    mov     %rdx, %r13            /* A */
    mov     %rcx, %r14            /* B */

    /* Compute n2 = n * n */
    mov     %rbx, %rax
    imul    %rbx, %rax
    mov     %rax, %rbp            /* n2 */

    /* Load constants into vector and scalar registers */
    vbroadcastsd  const_0_125(%rip), %ymm8   /* 0.125 */
    vbroadcastsd  const_0_25(%rip),  %ymm9   /* 0.25 */
    movsd         const_0_125(%rip), %xmm10  /* scalar 0.125 */
    movsd         const_0_25(%rip),  %xmm11  /* scalar 0.25 */

    /* Main time-step loop */
    test    %r12, %r12
    jz      .Lend_tsteps
.Ltsteps_loop:
    /* Two passes per time step: pass 0 (A->B), pass 1 (B->A) */
    xor     %r15, %r15            /* pass = 0 */
.Lpass_loop:
    /* Loop over i (1 .. n-2) */
    mov     $1, %r8               /* i = 1 */
.Li_loop:
    /* Loop over j (1 .. n-2) */
    mov     $1, %r9               /* j = 1 */
.Lj_loop:
    /* Select source and destination arrays for this pass */
    mov     %r13, %rax            /* src_base = A */
    mov     %r14, %rcx            /* dst_base = B */
    test    %r15, %r15
    cmovnz  %r14, %rax            /* if pass==1: src_base = B */
    cmovnz  %r13, %rcx            /* if pass==1: dst_base = A */

    /* Compute base pointers for the 5 source planes and 1 destination plane */
    lea     (%rbp,%rbp,4), %r10   /* %r10 = n2*8? Actually n2*8 = n2<<3. Let's use shift. */
    lea     (%rbx,%rbx,4), %r11   /* %r11 = n*8? Wait, n*8 = n<<3. Better: lea (,%rbp,8), %r10 */
    /* Recompute using shifts for clarity */
    lea     (,%rbp,8), %r10       /* stride_i8 = n2 * 8 */
    lea     (,%rbx,8), %r11       /* stride_j8 = n * 8 */

    mov     %r8, %rdx
    imul    %r10, %rdx            /* %rdx = i * stride_i8 */
    mov     %r9, %rsi
    imul    %r11, %rsi            /* %rsi = j * stride_j8 */

    lea     8(%rax,%rdx,%rsi), %rdi   /* %rdi = center_src_ptr (temporary) */
    lea     8(%rcx,%rdx,%rsi), %rsi   /* %rsi = center_dst_ptr */

    mov     %rdi, %rdx                    /* %rdx = center_src_ptr */
    lea     (%rdx,%r11,-1), %rdi          /* %rdi = left_src_ptr  (center - stride_j8) */
    lea     (%rdx,%r11), %rcx             /* %rcx = right_src_ptr (center + stride_j8) */
    mov     %r10, %rax                    /* save stride_i8 in %rax */
    lea     (%rdx,%rax,-1), %r10          /* %r10 = down_src_ptr  (center - stride_i8) */
    lea     (%rdx,%rax), %r11             /* %r11 = up_src_ptr    (center + stride_i8) */

    /* Vectorized k-loop: process 4 doubles per iteration */
    mov     %rbx, %rax
    sub     $2, %rax
    shr     $2, %rax                /* vec_count = (n-2)/4 */
    test    %rax, %rax
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rdx), %ymm0                   /* center_k */
    vmovupd -8(%rdx), %ymm1                 /* center_km1 (k-1) */
    vmovupd 8(%rdx), %ymm2                  /* center_kp1 (k+1) */
    vmovupd (%rdi), %ymm3                   /* left_k */
    vmovupd (%rcx), %ymm4                   /* right_k */
    vmovupd (%r10), %ymm5                   /* down_k */
    vmovupd (%r11), %ymm6                   /* up_k */

    vaddpd  %ymm4, %ymm3, %ymm7             /* left + right */
    vaddpd  %ymm5, %ymm7, %ymm7             /* + down */
    vaddpd  %ymm6, %ymm7, %ymm7             /* + up */
    vaddpd  %ymm1, %ymm7, %ymm7             /* + back (k-1) */
    vaddpd  %ymm2, %ymm7, %ymm7             /* + forward (k+1) */

    vmulpd  %ymm8, %ymm7, %ymm7             /* * 0.125 */
    vmulpd  %ymm9, %ymm0, %ymm0             /* center_k * 0.25 */
    vaddpd  %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rsi)                   /* store to destination */

    add     $32, %rdx
    add     $32, %rdi
    add     $32, %rcx
    add     $32, %r10
    add     $32, %r11
    add     $32, %rsi

    dec     %rax
    jnz     .Lvector_loop

/* Scalar remainder loop for k */
.Lscalar_loop:
    mov     %rbx, %rax
    sub     $2, %rax
    and     $3, %rax                /* rem = (n-2) % 4 */
    test    %rax, %rax
    jz      .Lend_k_loop

.Lscalar_iter:
    movsd   (%rdx), %xmm0                   /* center */
    movsd   -8(%rdx), %xmm1                 /* back */
    movsd   8(%rdx), %xmm2                  /* forward */
    movsd   (%rdi), %xmm3                   /* left */
    addsd   (%rcx), %xmm3                   /* + right */
    addsd   (%r10), %xmm3                   /* + down */
    addsd   (%r11), %xmm3                   /* + up */
    addsd   %xmm1, %xmm3                    /* + back */
    addsd   %xmm2, %xmm3                    /* + forward */
    mulsd   %xmm10, %xmm3                   /* * 0.125 */
    mulsd   %xmm11, %xmm0                   /* center * 0.25 */
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%rsi)                   /* store */

    add     $8, %rdx
    add     $8, %rdi
    add     $8, %rcx
    add     $8, %r10
    add     $8, %r11
    add     $8, %rsi

    dec     %rax
    jnz     .Lscalar_iter

.Lend_k_loop:
    /* Next j */
    inc     %r9
    lea     -1(%rbx), %rax          /* n-1 */
    cmp     %rax, %r9
    jl      .Lj_loop

    /* Next i */
    inc     %r8
    lea     -1(%rbx), %rax          /* n-1 */
    cmp     %rax, %r8
    jl      .Li_loop

    /* Next pass */
    inc     %r15
    cmp     $2, %r15
    jne     .Lpass_loop

    /* Next time step */
    dec     %r12
    jnz     .Ltsteps_loop

.Lend_tsteps:
    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
