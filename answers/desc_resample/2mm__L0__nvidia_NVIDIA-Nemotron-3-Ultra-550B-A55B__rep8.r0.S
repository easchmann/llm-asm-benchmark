/* mm2.S - Matrix multiplication: tmp = alpha*A*B; D = beta*D + tmp*C
 * 
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C, double *D)
 *
 * All matrices row-major. tmp is ni x nj scratch space. D updated in place.
 * Uses AVX2 (256-bit) vector instructions.
 */

.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers, set up frame pointer */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load stack arguments: B, C, D (7th, 8th, 9th pointer args) */
    mov     16(%rbp), %r10      /* B */
    mov     24(%rbp), %r11      /* C */
    mov     32(%rbp), %r12      /* D */

    /* Save sizes in callee-saved registers */
    mov     %rdi, %rbx          /* ni */
    mov     %rsi, %r13          /* nj */
    mov     %rdx, %r14          /* nk */
    mov     %rcx, %r15          /* nl */

    /* Broadcast alpha and beta to vector registers */
    vbroadcastsd %xmm0, %ymm0   /* alpha */
    vbroadcastsd %xmm1, %ymm1   /* beta */
    vxorpd  %ymm2, %ymm2, %ymm2 /* zero */

    /* ========== First kernel: tmp = alpha * A * B ========== */
    /* Save C and D bases (r11, r12) to free them for scratch */
    push    %r11
    push    %r12

    /* Registers now:
     *   r8 = tmp, r9 = A, r10 = B, r11/r12 free
     *   rbx = ni, r13 = nj, r14 = nk
     */
    xor     %rdi, %rdi          /* i = 0 */
.i_loop:
    cmp     %rbx, %rdi
    jge     .i_loop_end

    /* tmp_row = tmp + i * nj * 8 */
    mov     %rdi, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %r8, %rax           /* %rax = tmp_row */

    /* A_row = A + i * nk * 8 */
    mov     %rdi, %rcx
    imul    %r14, %rcx
    shl     $3, %rcx
    add     %r9, %rcx           /* %rcx = A_row */

    /* Zero tmp row */
    xor     %rdx, %rdx          /* j = 0 */
.zero_vec_loop:
    cmp     %r13, %rdx
    jge     .zero_vec_loop_end
    mov     %r13, %r12
    sub     %rdx, %r12
    cmp     $4, %r12
    jl      .zero_vec_loop_end
    vmovupd %ymm2, (%rax,%rdx,8)
    add     $4, %rdx
    jmp     .zero_vec_loop
.zero_vec_loop_end:
.zero_scalar_loop:
    cmp     %r13, %rdx
    jge     .zero_scalar_loop_end
    vmovsd  %xmm2, (%rax,%rdx,8)
    inc     %rdx
    jmp     .zero_scalar_loop
.zero_scalar_loop_end:

    /* k loop */
    xor     %rsi, %rsi          /* k = 0 */
.k_loop:
    cmp     %r14, %rsi
    jge     .k_loop_end

    /* a = A_row[k] */
    vmovsd  (%rcx,%rsi,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3     /* a * alpha */
    vbroadcastsd %xmm3, %ymm3

    /* B_row = B + k * nj * 8 */
    mov     %rsi, %r11
    imul    %r13, %r11
    shl     $3, %r11
    add     %r10, %r11          /* %r11 = B_row */

    /* j vector loop */
    xor     %rdx, %rdx
.j_vec_loop:
    cmp     %r13, %rdx
    jge     .j_vec_loop_end
    mov     %r13, %r12
    sub     %rdx, %r12
    cmp     $4, %r12
    jl      .j_vec_loop_end
    vmovupd (%rax,%rdx,8), %ymm4
    vmovupd (%r11,%rdx,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%rdx,8)
    add     $4, %rdx
    jmp     .j_vec_loop
.j_vec_loop_end:
.j_scalar_loop:
    cmp     %r13, %rdx
    jge     .j_scalar_loop_end
    vmovsd  (%rax,%rdx,8), %xmm4
    vmovsd  (%r11,%rdx,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rdx,8)
    inc     %rdx
    jmp     .j_scalar_loop
.j_scalar_loop_end:

    inc     %rsi
    jmp     .k_loop
.k_loop_end:

    inc     %rdi
    jmp     .i_loop
.i_loop_end:

    /* Restore C and D bases */
    pop     %r12
    pop     %r11

    /* ========== Second kernel: D = beta*D + tmp*C ========== */
    /* Registers:
     *   r8 = tmp, r11 = C, r12 = D
     *   rbx = ni, r13 = nj, r15 = nl
     */
    xor     %rdi, %rdi          /* i = 0 */
.i_loop2:
    cmp     %rbx, %rdi
    jge     .i_loop2_end

    /* D_row = D + i * nl * 8 */
    mov     %rdi, %rax
    imul    %r15, %rax
    shl     $3, %rax
    add     %r12, %rax          /* %rax = D_row */

    /* tmp_row = tmp + i * nj * 8 */
    mov     %rdi, %rcx
    imul    %r13, %rcx
    shl     $3, %rcx
    add     %r8, %rcx           /* %rcx = tmp_row */

    /* j vector loop over nl */
    xor     %rdx, %rdx          /* j = 0 */
.j_vec_loop2:
    cmp     %r15, %rdx
    jge     .j_vec_loop2_end
    mov     %r15, %r10
    sub     %rdx, %r10
    cmp     $4, %r10
    jl      .j_vec_loop2_end

    vmovupd (%rax,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4       /* D_vec *= beta */

    /* k loop over nj */
    xor     %rsi, %rsi
.k_loop2:
    cmp     %r13, %rsi
    jge     .k_loop2_end

    vmovsd  (%rcx,%rsi,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* C_row = C + k * nl * 8 */
    mov     %rsi, %r9
    imul    %r15, %r9
    shl     $3, %r9
    add     %r11, %r9           /* %r9 = C_row */

    vmovupd (%r9,%rdx,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    inc     %rsi
    jmp     .k_loop2
.k_loop2_end:

    vmovupd %ymm4, (%rax,%rdx,8)

    add     $4, %rdx
    jmp     .j_vec_loop2
.j_vec_loop2_end:

    /* scalar remainder for j */
.j_scalar_loop2:
    cmp     %r15, %rdx
    jge     .j_scalar_loop2_end

    vmovsd  (%rax,%rdx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4

    xor     %rsi, %rsi
.k_scalar_loop2:
    cmp     %r13, %rsi
    jge     .k_scalar_loop2_end

    vmovsd  (%rcx,%rsi,8), %xmm3
    mov     %rsi, %r9
    imul    %r15, %r9
    shl     $3, %r9
    add     %r11, %r9
    vmovsd  (%r9,%rdx,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    inc     %rsi
    jmp     .k_scalar_loop2
.k_scalar_loop2_end:

    vmovsd  %xmm4, (%rax,%rdx,8)

    inc     %rdx
    jmp     .j_scalar_loop2
.j_scalar_loop2_end:

    inc     %rdi
    jmp     .i_loop2
.i_loop2_end:

    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
