.text
.globl mm3
.type mm3, @function

mm3:
    /* ---------- Prologue: save callee‑saved registers ---------- */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---------- Load integer sizes into callee‑saved registers ---------- */
    mov     %rdi, %r12        /* ni  */
    mov     %rsi, %r13        /* nj  */
    mov     %rdx, %r14        /* nk  */
    mov     %rcx, %r15        /* nl  */
    mov     %r8,  %rbx        /* nm  */

    /* ---------- Load pointer arguments from stack (after 6 pushes) ---------- */
    mov     56(%rsp), %r10    /* A  */
    mov     64(%rsp), %r11    /* B  */
    mov     72(%rsp), %rsi    /* F  */
    mov     80(%rsp), %rdi    /* C  */
    mov     88(%rsp), %rbp    /* D  */
    mov     96(%rsp), %r8     /* G  */
    /* r9 already holds E */

    /* ================================================================
     * 1st multiplication:  E = A * B   (ni x nj = ni x nk  *  nk x nj)
     * ================================================================ */
    /* Registers during this phase:
     *   r9  = E base
     *   r10 = A base
     *   r11 = free (was B base, now in rbx)
     *   r8  = current E row
     *   r15 = current A row (temporarily holds nl, saved on stack)
     *   rbx = current B row (temporarily holds nm, saved on stack)
     *   rsi = stride_B = stride_E = nj*8
     *   rdi = stride_A = nk*8
     *   rax = i counter (ni)
     *   rdx = k counter (nk)
     *   rcx = j index
     *   r13 = nj (constant)
     *   r14 = nk (constant)
     */
    mov     %r9, %r8          /* current E row = E base */
    mov     %r10, %r15        /* current A row = A base */
    mov     %r11, %rbx        /* current B row = B base */
    lea     (,%r13,8), %rsi   /* stride_B = stride_E = nj * 8 */
    lea     (,%r14,8), %rdi   /* stride_A = nk * 8 */
    mov     %r12, %rax        /* i counter = ni */

.L_outer1:
    /* Zero E[i, 0..nj-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rcx, %rcx
    mov     %r13, %r11        /* r11 = nj */
    shr     $2, %r11          /* vector_count = nj/4 */
    jz      .L_scalar_zero1
.L_vec_zero1:
    vmovupd %ymm0, (%r8,%rcx,8)
    add     $4, %rcx
    dec     %r11
    jnz     .L_vec_zero1
.L_scalar_zero1:
    cmp     %rcx, %r13
    jae     .L_done_zero1
    vmovsd  %xmm0, (%r8,%rcx,8)
    inc     %rcx
    jmp     .L_scalar_zero1
.L_done_zero1:

    /* Middle loop over k */
    mov     %r14, %rdx        /* k counter = nk */
    mov     %r11, %rbx        /* reset B row to B base (r11 is free, but we need B base? Actually B base is in r11 originally, but we moved to rbx. Wait: we did mov %r11, %rbx earlier. So B base is in rbx? No, we did mov %r11, %rbx at start. So rbx holds B base. But then we used rbx as current B row. So we need to reset rbx to B base. But we overwrote rbx with current B row. We need to keep B base somewhere. Let's keep B base in r11. */
    /* Correction: At start, we have A base in r10, B base in r11. We set current A row = r15 = r10. Current B row = rbx = r11. But then we need B base later to reset. So we should keep B base in a register. Let's keep B base in r11. So we do: mov %r11, %rbx (current B row). But then r11 still holds B base. Good. So reset is mov %r11, %rbx. */
    mov     %r11, %rbx        /* reset B row to B base */
.L_middle1:
    /* Broadcast A[i,k] */
    vbroadcastsd (%r15), %ymm1    /* load A[i,k] and broadcast to 4 lanes */

    /* Inner vector loop over j (0..nj-1 step 4) */
    xor     %rcx, %rcx
    mov     %r13, %r11        /* r11 = nj */
    shr     $2, %r11          /* vector_count = nj/4 */
    jz      .L_scalar_inner1
.L_vec_inner1:
    vmovupd (%rbx,%rcx,8), %ymm2      /* B[k, j:j+3] */
    vmovupd (%r8,%rcx,8), %ymm3       /* E[i, j:j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm3   /* ymm3 = ymm3 + ymm1 * ymm2 */
    vmovupd %ymm3, (%r8,%rcx,8)       /* store back */
    add     $4, %rcx
    dec     %r11
    jnz     .L_vec_inner1
.L_scalar_inner1:
    cmp     %rcx, %r13
    jae     .L_done_inner1
    vmovsd  (%rbx,%rcx,8), %xmm2
    vmovsd  (%r8,%rcx,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2       /* xmm1 low lane holds broadcast scalar */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rcx,8)
    inc     %rcx
    jmp     .L_scalar_inner1
.L_done_inner1:

    /* Advance pointers */
    add     $8, %r15                /* next A element in row */
    add     %rsi, %rbx              /* next B row (stride_B) */
    dec     %rdx
    jnz     .L_middle1

    /* Advance to next row of E and A */
    add     %rsi, %r8               /* next E row (stride_E) */
    add     %rdi, %r15              /* next A row (stride_A) */
    dec     %rax
    jnz     .L_outer1

    /* Restore r15 (nl) and rbx (nm) from stack */
    mov     0(%rsp), %r15           /* saved r15 = nl */
    mov     40(%rsp), %rbx          /* saved rbx = nm */

    /* ================================================================
     * 2nd multiplication:  F = C * D   (nj x nl = nj x nm  *  nm x nl)
     * ================================================================ */
    /* Registers:
     *   rdi = C base
     *   rbp = D base
     *   rsi = F base
     *   r8  = current F row
     *   r9  = current C row
     *   r10 = current D row
     *   r11 = stride_C = nm*8
     *   r12 = stride_D = stride_F = nl*8 (temporarily, ni saved on stack)
     *   r13 = nj (constant)
     *   r15 = nl (constant)
     *   rbx = nm (constant)
     *   rax = i counter (nj)
     *   rdx = k counter (nm)
     *   rcx = j index
     *   r14 = free (nk, not used)
     */
    lea     (,%rbx,8), %r11         /* stride_C = nm * 8 */
    lea     (,%r15,8), %r12         /* stride_D = stride_F = nl * 8 */
    mov     %rsi, %r8               /* current F row = F base */
    mov     %rdi, %r9               /* current C row = C base */
    mov     %r13, %rax              /* i counter = nj */

.L_outer2:
    /* Zero F[i, 0..nl-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rcx, %rcx
    mov     %r15, %r14        /* use r14 as vector_count (free) */
    shr     $2, %r14          /* vector_count = nl/4 */
    jz      .L_scalar_zero2
.L_vec_zero2:
    vmovupd %ymm0, (%r8,%rcx,8)
    add     $4, %rcx
    dec     %r14
    jnz     .L_vec_zero2
.L_scalar_zero2:
    cmp     %rcx, %r15
    jae     .L_done_zero2
    vmovsd  %xmm0, (%r8,%rcx,8)
    inc     %rcx
    jmp     .L_scalar_zero2
.L_done_zero2:

    /* Middle loop over k */
    mov     %rbx, %rdx              /* k counter = nm */
    mov     %rbp, %r10              /* current D row = D base */
.L_middle2:
    vbroadcastsd (%r9), %ymm1       /* load C[i,k] */

    /* Inner vector loop over j (0..nl-1 step 4) */
    xor     %rcx, %rcx
    mov     %r15, %r14        /* vector_count = nl/4 */
    shr     $2, %r14
    jz      .L_scalar_inner2
.L_vec_inner2:
    vmovupd (%r10,%rcx,8), %ymm2
    vmovupd (%r8,%rcx,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%rcx,8)
    add     $4, %rcx
    dec     %r14
    jnz     .L_vec_inner2
.L_scalar_inner2:
    cmp     %rcx, %r15
    jae     .L_done_inner2
    vmovsd  (%r10,%rcx,8), %xmm2
    vmovsd  (%r8,%rcx,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rcx,8)
    inc     %rcx
    jmp     .L_scalar_inner2
.L_done_inner2:

    add     $8, %r9                 /* next C element */
    add     %r12, %r10              /* next D row (stride_D) */
    dec     %rdx
    jnz     .L_middle2

    add     %r12, %r8               /* next F row (stride_F) */
    add     %r11, %r9               /* next C row (stride_C) */
    dec     %rax
    jnz     .L_outer2

    /* Restore r12 (ni) from stack */
    mov     24(%rsp), %r12          /* saved r12 = ni */

    /* ================================================================
     * 3rd multiplication:  G = E * F   (ni x nl = ni x nj  *  nj x nl)
     * ================================================================ */
    /* Registers:
     *   r9  = E base
     *   rsi = F base
     *   r8  = G base
     *   r10 = current G row
     *   r11 = current E row
     *   rbp = current F row
     *   rdi = stride_E = nj*8
     *   r12 = stride_F = stride_G = nl*8
     *   r13 = nj (constant)
     *   r15 = nl (constant)
     *   rax = i counter (ni)
     *   rdx = k counter (nj)
     *   rcx = j index
     *   r14 = free (nk, not used)
     */
    mov     %r12, %rax              /* i counter = ni (before overwriting r12) */
    lea     (,%r13,8), %rdi         /* stride_E = nj * 8 */
    lea     (,%r15,8), %r12         /* stride_F = stride_G = nl * 8 */
    mov     %r8, %r10               /* current G row = G base */
    mov     %r9, %r11               /* current E row = E base */
    mov     %rsi, %rbp              /* current F row = F base */

.L_outer3:
    /* Zero G[i, 0..nl-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rcx, %rcx
    mov     %r15, %r14        /* vector_count = nl/4 */
    shr     $2, %r14
    jz      .L_scalar_zero3
.L_vec_zero3:
    vmovupd %ymm0, (%r10,%rcx,8)
    add     $4, %rcx
    dec     %r14
    jnz     .L_vec_zero3
.L_scalar_zero3:
    cmp     %rcx, %r15
    jae     .L_done_zero3
    vmovsd  %xmm0, (%r10,%rcx,8)
    inc     %rcx
    jmp     .L_scalar_zero3
.L_done_zero3:

    /* Middle loop over k */
    mov     %r13, %rdx              /* k counter = nj */
    mov     %rsi, %rbp              /* reset F row to F base */
.L_middle3:
    vbroadcastsd (%r11), %ymm1      /* load E[i,k] */

    /* Inner vector loop over j (0..nl-1 step 4) */
    xor     %rcx, %rcx
    mov     %r15, %r14        /* vector_count = nl/4 */
    shr     $2, %r14
    jz      .L_scalar_inner3
.L_vec_inner3:
    vmovupd (%rbp,%rcx,8), %ymm2
    vmovupd (%r10,%rcx,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r10,%rcx,8)
    add     $4, %rcx
    dec     %r14
    jnz     .L_vec_inner3
.L_scalar_inner3:
    cmp     %rcx, %r15
    jae     .L_done_inner3
    vmovsd  (%rbp,%rcx,8), %xmm2
    vmovsd  (%r10,%rcx,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rcx,8)
    inc     %rcx
    jmp     .L_scalar_inner3
.L_done_inner3:

    add     $8, %r11                /* next E element */
    add     %r12, %rbp              /* next F row (stride_F) */
    dec     %rdx
    jnz     .L_middle3

    add     %r12, %r10              /* next G row (stride_G) */
    add     %rdi, %r11              /* next E row (stride_E) */
    dec     %rax
    jnz     .L_outer3

    /* ---------- Epilogue: restore callee‑saved registers ---------- */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
