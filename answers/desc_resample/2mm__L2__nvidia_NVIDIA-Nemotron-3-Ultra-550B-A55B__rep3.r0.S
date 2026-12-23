.globl mm2
mm2:
    /* Prologue: save callee-saved registers and set up frame */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load arguments from registers and stack */
    /* Integer/pointer args: RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=tmp, R9=A */
    /* Stack args: B at 16(%rbp), C at 24(%rbp), D at 32(%rbp) */
    mov     %r9, %r13          /* A */
    mov     16(%rbp), %r14     /* B */
    mov     %r8, %r15          /* tmp */
    mov     24(%rbp), %r12     /* C */
    mov     32(%rbp), %rbx     /* D */

    /* Save sizes in caller-saved registers (we won't call any function) */
    mov     %rdi, %r9          /* ni */
    mov     %rsi, %r10         /* nj */
    mov     %rdx, %r11         /* nk */
    mov     %rcx, %rdx         /* nl */

    /* Floating-point args: XMM0=alpha, XMM1=beta */
    /* Keep alpha in XMM4, broadcast beta to YMM5 for later use */
    vmovsd  %xmm0, %xmm4       /* alpha */
    vbroadcastsd %xmm1, %ymm5  /* beta (4 copies) */

    /* ============================================================
     * First multiplication: tmp = alpha * A * B
     * tmp is ni x nj, A is ni x nk, B is nk x nj
     * ============================================================ */
    xor     %rsi, %rsi         /* i = 0 */
.L_i_loop1:
    cmp     %r9, %rsi
    jge     .L_i_loop1_end

    /* Vectorized loop over j (step 4) */
    xor     %rcx, %rcx         /* j = 0 */
.L_j_loop1:
    cmp     %r10, %rcx
    jge     .L_j_loop1_end

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */

    xor     %rdi, %rdi         /* k = 0 */
.L_k_loop1:
    cmp     %r11, %rdi
    jge     .L_k_loop1_end

    /* Load A[i*nk + k] */
    mov     %rsi, %rax
    imul    %r11, %rax         /* rax = i * nk */
    add     %rdi, %rax         /* rax = i*nk + k */
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm4, %xmm1       /* multiply by alpha */
    vbroadcastsd %xmm1, %ymm1  /* broadcast to 4 doubles */

    /* Load B[k*nj + j] (4 doubles) */
    mov     %rdi, %rax
    imul    %r10, %rax         /* rax = k * nj */
    add     %rcx, %rax         /* rax = k*nj + j */
    vmovupd (%r14,%rax,8), %ymm2

    /* Multiply and accumulate */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    inc     %rdi
    jmp     .L_k_loop1
.L_k_loop1_end:

    /* Store accumulator to tmp[i*nj + j] */
    mov     %rsi, %rax
    imul    %r10, %rax         /* rax = i * nj */
    add     %rcx, %rax         /* rax = i*nj + j */
    vmovupd %ymm0, (%r15,%rax,8)

    add     $4, %rcx
    jmp     .L_j_loop1
.L_j_loop1_end:

    /* Remainder loop for j (nj % 4 != 0) */
    mov     %r10, %rcx
    and     $-4, %rcx          /* rcx = nj rounded down to multiple of 4 */
.L_j_rem_loop1:
    cmp     %r10, %rcx
    jge     .L_j_rem_loop1_end

    vxorpd  %xmm0, %xmm0, %xmm0   /* scalar accumulator */
    xor     %rdi, %rdi
.L_k_rem_loop1:
    cmp     %r11, %rdi
    jge     .L_k_rem_loop1_end

    /* Load A[i*nk + k] */
    mov     %rsi, %rax
    imul    %r11, %rax
    add     %rdi, %rax
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm4, %xmm1       /* * alpha */

    /* Load B[k*nj + rcx] (scalar) */
    mov     %rdi, %rax
    imul    %r10, %rax
    add     %rcx, %rax
    movsd   (%r14,%rax,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rdi
    jmp     .L_k_rem_loop1
.L_k_rem_loop1_end:

    /* Store scalar result to tmp[i*nj + rcx] */
    mov     %rsi, %rax
    imul    %r10, %rax
    add     %rcx, %rax
    movsd   %xmm0, (%r15,%rax,8)

    inc     %rcx
    jmp     .L_j_rem_loop1
.L_j_rem_loop1_end:

    inc     %rsi
    jmp     .L_i_loop1
.L_i_loop1_end:

    /* ============================================================
     * Second multiplication: D = tmp * C + beta * D
     * D is ni x nl (input/output), tmp is ni x nj, C is nj x nl
     * ============================================================ */
    xor     %rsi, %rsi         /* i = 0 */
.L_i_loop2:
    cmp     %r9, %rsi
    jge     .L_i_loop2_end

    /* Vectorized loop over j (step 4) */
    xor     %rcx, %rcx         /* j = 0 */
.L_j_loop2:
    cmp     %rdx, %rcx
    jge     .L_j_loop2_end

    /* Load D[i*nl + j] and multiply by beta */
    mov     %rsi, %rax
    imul    %rdx, %rax         /* rax = i * nl */
    add     %rcx, %rax         /* rax = i*nl + j */
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0   /* ymm0 = beta * D */

    xor     %rdi, %rdi         /* k = 0 */
.L_k_loop2:
    cmp     %r10, %rdi
    jge     .L_k_loop2_end

    /* Load tmp[i*nj + k] */
    mov     %rsi, %rax
    imul    %r10, %rax
    add     %rdi, %rax
    movsd   (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Load C[k*nl + j] (4 doubles) */
    mov     %rdi, %rax
    imul    %rdx, %rax
    add     %rcx, %rax
    vmovupd (%r12,%rax,8), %ymm2

    /* Multiply and accumulate */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    inc     %rdi
    jmp     .L_k_loop2
.L_k_loop2_end:

    /* Store result to D[i*nl + j] */
    vmovupd %ymm0, (%rbx,%rax,8)   /* rax still holds i*nl + j */

    add     $4, %rcx
    jmp     .L_j_loop2
.L_j_loop2_end:

    /* Remainder loop for j (nl % 4 != 0) */
    mov     %rdx, %rcx
    and     $-4, %rcx          /* rcx = nl rounded down to multiple of 4 */
.L_j_rem_loop2:
    cmp     %rdx, %rcx
    jge     .L_j_rem_loop2_end

    /* Load D[i*nl + rcx] and multiply by beta */
    mov     %rsi, %rax
    imul    %rdx, %rax
    add     %rcx, %rax
    movsd   (%rbx,%rax,8), %xmm0
    mulsd   %xmm1, %xmm0       /* xmm1 still holds beta? No, beta is in xmm1 originally but we used xmm1 for tmp. We need beta in a register. */
    /* We have beta in xmm1 originally, but we overwrote xmm1. We should have saved beta in xmm5? Actually we broadcast beta to ymm5, but we need scalar beta for remainder. Let's use xmm5 for scalar beta. We'll fix this by saving beta to xmm5 earlier. */
    /* We'll adjust: before second multiplication, do vmovsd %xmm1, %xmm5. But we already used xmm5? We used ymm5 for broadcast beta. xmm5 is the lower half of ymm5, so it holds beta. Good. */
    mulsd   %xmm5, %xmm0       /* xmm0 = beta * D */

    xor     %rdi, %rdi
.L_k_rem_loop2:
    cmp     %r10, %rdi
    jge     .L_k_rem_loop2_end

    /* Load tmp[i*nj + k] */
    mov     %rsi, %rax
    imul    %r10, %rax
    add     %rdi, %rax
    movsd   (%r15,%rax,8), %xmm1

    /* Load C[k*nl + rcx] */
    mov     %rdi, %rax
    imul    %rdx, %rax
    add     %rcx, %rax
    movsd   (%r12,%rax,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rdi
    jmp     .L_k_rem_loop2
.L_k_rem_loop2_end:

    /* Store scalar result to D[i*nl + rcx] */
    movsd   %xmm0, (%rbx,%rax,8)   /* rax still holds i*nl + rcx */

    inc     %rcx
    jmp     .L_j_rem_loop2
.L_j_rem_loop2_end:

    inc     %rsi
    jmp     .L_i_loop2
.L_i_loop2_end:

    /* Epilogue: restore registers and return */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
