/* jacobi2d.s - x86-64 AT&T assembly implementation of the 5-point Jacobi stencil */

.section .rodata
.align 8
.LC0:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function

/* void jacobi2d(long tsteps, long n, double *A, double *B) */
/* rdi = tsteps, rsi = n, rdx = A, rcx = B */

jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Store arguments in callee-saved registers */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* Compute row_stride = n * 8 bytes */
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rbx          /* rbx = row_stride */

    /* interior rows = n-2 */
    leaq    -2(%r13), %r9       /* r9 = M = n-2 */

    /* Load constant 0.2 into all lanes of ymm5 (and xmm5) */
    vbroadcastsd .LC0(%rip), %ymm5

    testq   %r12, %r12
    jz      .L_done             /* if tsteps == 0, nothing to do */

.L_step_loop:
    /* ---------------- First pass: compute B from A ---------------- */
    movq    $1, %r10            /* i = 1 */
    /* No need for a separate condition check; we know n>=3, so i=1 is always valid */

.L_fp_body:
    /* Compute pointers for row i */
    /* rax = A + i*row_stride + 8 */
    movq    %r14, %rax
    movq    %r10, %rdx
    imulq   %rbx, %rdx
    addq    %rdx, %rax
    addq    $8, %rax

    /* rdx = row_A_im1 = rax - row_stride */
    movq    %rax, %rdx
    subq    %rbx, %rdx

    /* rcx = row_A_ip1 = rax + row_stride */
    movq    %rax, %rcx
    addq    %rbx, %rcx

    /* rsi = B + i*row_stride + 8 */
    movq    %r15, %rsi
    movq    %r10, %rdi
    imulq   %rbx, %rdi
    addq    %rdi, %rsi
    addq    $8, %rsi

    /* Set up registers for inner loop */
    movq    %rax, %rdi          /* center = A[i] */
    movq    %rdx, %r8           /* up = A[i-1] (keep original r9 M) */
    movq    %rcx, %r11          /* down = A[i+1] */
    movq    %rsi, %rcx          /* dest = B[i] */
    movq    %r8, %rsi           /* up = A[i-1] */
    movq    %r11, %rdx          /* down = A[i+1] */

    /* Vector loop count = floor(M/4) */
    movq    %r9, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_fp_scalar_rem

.L_fp_vec_loop:
    vmovupd (%rdi), %ymm0       /* center */
    vmovupd -8(%rdi), %ymm1     /* left */
    vmovupd 8(%rdi), %ymm2      /* right */
    vmovupd (%rsi), %ymm3       /* up */
    vmovupd (%rdx), %ymm4       /* down */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm5, %ymm0, %ymm0 /* *0.2 */
    vmovupd %ymm0, (%rcx)       /* store to B */

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %r8
    jnz     .L_fp_vec_loop

.L_fp_scalar_rem:
    movq    %r9, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .L_fp_row_done

.L_fp_scalar_loop:
    movsd   (%rdi), %xmm0
    movsd   -8(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   (%rsi), %xmm3
    movsd   (%rdx), %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0        /* *0.2 (low double of xmm5) */
    movsd   %xmm0, (%rcx)
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r8
    jnz     .L_fp_scalar_loop

.L_fp_row_done:
    incq    %r10
    cmpq    %r9, %r10
    jle     .L_fp_body          /* while i <= n-2 */

    /* ---------------- Second pass: compute A from B ---------------- */
    movq    $1, %r10            /* i = 1 */

.L_sp_body:
    /* Compute pointers for row i */
    /* rax = B + i*row_stride + 8 */
    movq    %r15, %rax
    movq    %r10, %rdx
    imulq   %rbx, %rdx
    addq    %rdx, %rax
    addq    $8, %rax

    /* rdx = row_B_im1 = rax - row_stride */
    movq    %rax, %rdx
    subq    %rbx, %rdx

    /* rcx = row_B_ip1 = rax + row_stride */
    movq    %rax, %rcx
    addq    %rbx, %rcx

    /* rsi = A + i*row_stride + 8 */
    movq    %r14, %rsi
    movq    %r10, %rdi
    imulq   %rbx, %rdi
    addq    %rdi, %rsi
    addq    $8, %rsi

    /* Set up registers for inner loop */
    movq    %rax, %rdi          /* center = B[i] */
    movq    %rdx, %r8           /* up = B[i-1] */
    movq    %rcx, %r11          /* down = B[i+1] */
    movq    %rsi, %rcx          /* dest = A[i] */
    movq    %r8, %rsi           /* up = B[i-1] */
    movq    %r11, %rdx          /* down = B[i+1] */

    /* Vector loop count = floor(M/4) */
    movq    %r9, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_sp_scalar_rem

.L_sp_vec_loop:
    vmovupd (%rdi), %ymm0       /* center */
    vmovupd -8(%rdi), %ymm1     /* left */
    vmovupd 8(%rdi), %ymm2      /* right */
    vmovupd (%rsi), %ymm3       /* up */
    vmovupd (%rdx), %ymm4       /* down */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm5, %ymm0, %ymm0 /* *0.2 */
    vmovupd %ymm0, (%rcx)       /* store to A */

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %r8
    jnz     .L_sp_vec_loop

.L_sp_scalar_rem:
    movq    %r9, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .L_sp_row_done

.L_sp_scalar_loop:
    movsd   (%rdi), %xmm0
    movsd   -8(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   (%rsi), %xmm3
    movsd   (%rdx), %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0        /* *0.2 */
    movsd   %xmm0, (%rcx)
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r8
    jnz     .L_sp_scalar_loop

.L_sp_row_done:
    incq    %r10
    cmpq    %r9, %r10
    jle     .L_sp_body          /* while i <= n-2 */

    /* Decrement tsteps and loop */
    decq    %r12
    jnz     .L_step_loop

.L_done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
