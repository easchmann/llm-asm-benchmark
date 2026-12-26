.section .rodata
c_0_2:
    .double 0.2

.section .text
.global jacobi2d
.type jacobi2d, @function

jacobi2d:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Argument registers (System V AMD64):
       rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov     %rdi, %rbx          /* rbx = tsteps (outer loop counter) */
    mov     %rsi, %r12          /* r12 = n */
    mov     %rdx, %r14          /* r14 = A base */
    mov     %rcx, %r15          /* r15 = B base */

    /* Compute row stride in bytes: n * 8 */
    lea     (%r12,%r12,3), %r13     /* r13 = n*4 */
    shl     $1, %r13                /* r13 = n*8 (row stride) */

    /* Precompute n_minus_2, num_vectors, remainder */
    mov     %r12, %r10
    sub     $2, %r10                /* r10 = n_minus_2 = n - 2 */
    mov     %r10, %r11
    shr     $2, %r11                /* r11 = num_vectors = (n-2) / 4 */
    mov     %r10, %r9
    and     $3, %r9                 /* r9 = remainder = (n-2) % 4 */

    /* Load constant 0.2 into ymm0 (broadcast to 4 lanes) */
    vmovsd  c_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* ==================== OUTER LOOP OVER tsteps ==================== */
outer_loop:
    /* ------------------------------------------------------------
     * PHASE 1: B from A
     * src_base = r14 (A), dst_base = r15 (B)
     * ------------------------------------------------------------ */
    /* Initialize row bases for i = 1 */
    lea     (%r14,%r13), %rsi       /* rsi = A + 1*stride (current row i=1) */
    mov     %r14, %rdx              /* rdx = A + 0*stride (row above i=0) */
    lea     (%r14,%r13,2), %rcx     /* rcx = A + 2*stride (row below i=2) */
    lea     (%r15,%r13), %r8        /* r8  = B + 1*stride (destination row i=1) */
    mov     $1, %rdi                /* rdi = row index i = 1 */

phase1_row_loop:
    mov     $8, %rax                /* rax = byte offset for j=1 (first interior column) */

    /* ---- Vector loop: process 4 columns per iteration ---- */
    mov     %r11, %r10              /* r10 = num_vectors (temporary counter) */
    test    %r10, %r10
    jz      phase1_remainder

phase1_vector_loop:
    /* Load 5 vectors (unaligned, 32 bytes each) */
    vmovupd (%rsi,%rax,1), %ymm2    /* center: A[i][j..j+3] */
    vmovupd -8(%rsi,%rax,1), %ymm1  /* left:   A[i][j-1..j+2] */
    vmovupd 8(%rsi,%rax,1), %ymm3   /* right:  A[i][j+1..j+4] */
    vmovupd (%rdx,%rax,1), %ymm4    /* up:     A[i-1][j..j+3] */
    vmovupd (%rcx,%rax,1), %ymm5    /* down:   A[i+1][j..j+3] */

    /* Sum = left + center + right + up + down */
    vaddpd  %ymm1, %ymm2, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm6, %ymm6

    /* Store to B */
    vmovupd %ymm6, (%r8,%rax,1)

    add     $32, %rax               /* advance by 4*8 bytes */
    dec     %r10
    jnz     phase1_vector_loop

    /* ---- Remainder handling (1-3 columns) ---- */
phase1_remainder:
    mov     %r9, %r10               /* r10 = remainder count (0..3) */
    test    %r10, %r10
    jz      phase1_advance_row

    /* Element 1 */
    vmovsd  -8(%rsi,%rax,1), %xmm1  /* left */
    vmovsd  (%rsi,%rax,1), %xmm2    /* center */
    vmovsd  8(%rsi,%rax,1), %xmm3   /* right */
    vmovsd  (%rdx,%rax,1), %xmm4    /* up */
    vmovsd  (%rcx,%rax,1), %xmm5    /* down */
    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,1)
    add     $8, %rax
    dec     %r10
    jz      phase1_advance_row

    /* Element 2 */
    vmovsd  -8(%rsi,%rax,1), %xmm1
    vmovsd  (%rsi,%rax,1), %xmm2
    vmovsd  8(%rsi,%rax,1), %xmm3
    vmovsd  (%rdx,%rax,1), %xmm4
    vmovsd  (%rcx,%rax,1), %xmm5
    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,1)
    add     $8, %rax
    dec     %r10
    jz      phase1_advance_row

    /* Element 3 */
    vmovsd  -8(%rsi,%rax,1), %xmm1
    vmovsd  (%rsi,%rax,1), %xmm2
    vmovsd  8(%rsi,%rax,1), %xmm3
    vmovsd  (%rdx,%rax,1), %xmm4
    vmovsd  (%rcx,%rax,1), %xmm5
    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,1)

phase1_advance_row:
    /* Move all row bases down by one row */
    add     %r13, %rsi
    add     %r13, %rdx
    add     %r13, %rcx
    add     %r13, %r8
    inc     %rdi                    /* i++ */

    /* Check if i <= n-2 */
    lea     -2(%r12), %r10          /* r10 = n_minus_2 */
    cmp     %r10, %rdi
    jle     phase1_row_loop

    /* ------------------------------------------------------------
     * PHASE 2: A from B
     * src_base = r15 (B), dst_base = r14 (A)
     * ------------------------------------------------------------ */
    /* Initialize row bases for i = 1 */
    lea     (%r15,%r13), %rsi       /* rsi = B + 1*stride (current row i=1) */
    mov     %r15, %rdx              /* rdx = B + 0*stride (row above i=0) */
    lea     (%r15,%r13,2), %rcx     /* rcx = B + 2*stride (row below i=2) */
    lea     (%r14,%r13), %r8        /* r8  = A + 1*stride (destination row i=1) */
    mov     $1, %rdi                /* rdi = row index i = 1 */

phase2_row_loop:
    mov     $8, %rax                /* rax = byte offset for j=1 */

    /* ---- Vector loop ---- */
    mov     %r11, %r10              /* r10 = num_vectors */
    test    %r10, %r10
    jz      phase2_remainder

phase2_vector_loop:
    vmovupd (%rsi,%rax,1), %ymm2    /* center */
    vmovupd -8(%rsi,%rax,1), %ymm1  /* left */
    vmovupd 8(%rsi,%rax,1), %ymm3   /* right */
    vmovupd (%rdx,%rax,1), %ymm4    /* up */
    vmovupd (%rcx,%rax,1), %ymm5    /* down */

    vaddpd  %ymm1, %ymm2, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%r8,%rax,1)

    add     $32, %rax
    dec     %r10
    jnz     phase2_vector_loop

    /* ---- Remainder handling ---- */
phase2_remainder:
    mov     %r9, %r10
    test    %r10, %r10
    jz      phase2_advance_row

    /* Element 1 */
    vmovsd  -8(%rsi,%rax,1), %xmm1
    vmovsd  (%rsi,%rax,1), %xmm2
    vmovsd  8(%rsi,%rax,1), %xmm3
    vmovsd  (%rdx,%rax,1), %xmm4
    vmovsd  (%rcx,%rax,1), %xmm5
    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,1)
    add     $8, %rax
    dec     %r10
    jz      phase2_advance_row

    /* Element 2 */
    vmovsd  -8(%rsi,%rax,1), %xmm1
    vmovsd  (%rsi,%rax,1), %xmm2
    vmovsd  8(%rsi,%rax,1), %xmm3
    vmovsd  (%rdx,%rax,1), %xmm4
    vmovsd  (%rcx,%rax,1), %xmm5
    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,1)
    add     $8, %rax
    dec     %r10
    jz      phase2_advance_row

    /* Element 3 */
    vmovsd  -8(%rsi,%rax,1), %xmm1
    vmovsd  (%rsi,%rax,1), %xmm2
    vmovsd  8(%rsi,%rax,1), %xmm3
    vmovsd  (%rdx,%rax,1), %xmm4
    vmovsd  (%rcx,%rax,1), %xmm5
    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,1)

phase2_advance_row:
    add     %r13, %rsi
    add     %r13, %rdx
    add     %r13, %rcx
    add     %r13, %r8
    inc     %rdi

    lea     -2(%r12), %r10
    cmp     %r10, %rdi
    jle     phase2_row_loop

    /* ---- End of one timestep ---- */
    dec     %rbx
    jnz     outer_loop

    /* Epilogue */
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi2d, .-jacobi2d
