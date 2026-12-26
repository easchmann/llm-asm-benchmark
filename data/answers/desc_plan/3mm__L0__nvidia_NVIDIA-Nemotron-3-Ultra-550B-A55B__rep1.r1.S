.global mm3
.type mm3, @function

mm3:
    /* ---------- Prologue: save callee‑saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate 32 bytes on stack for spilled base pointers (D, B, C) */
    subq    $32, %rsp

    /* ---------- Register assignment for sizes (callee‑saved) ---- */
    movq    %rdi, %r12        /* ni  */
    movq    %rsi, %r13        /* nj  */
    movq    %rdx, %r14        /* nk  */
    movq    %rcx, %r15        /* nl  */
    movq    %r8,  %rbx        /* nm  */

    /* ---------- Load stack arguments (7th–12th) ---------------- */
    /* After 6 pushes, RSP = original_RSP - 48.
       Stack args at original_RSP+8 .. +48 → now at RSP+56 .. +96.
       But we just subtracted 32, so they are at RSP+88 .. +128. */
    movq    %r9,  %r10        /* E (6th arg in R9) → preserve in R10 */
    movq    88(%rsp), %r11    /* A */
    movq    96(%rsp), %r9     /* B */
    movq    104(%rsp), %r8    /* F */
    movq    112(%rsp), %rax   /* C */
    movq    120(%rsp), %rcx   /* D */
    movq    128(%rsp), %rdx   /* G */

    /* ---------- Spill base pointers to allocated stack space ---- */
    movq    %rcx, 0(%rsp)     /* save D_base */
    movq    %r9,  8(%rsp)     /* save B_base */
    movq    %rax, 16(%rsp)    /* save C_base */

    /* ---------- Constant zero vector --------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0

/* ================================================================
 * 1)  E = A * B      (ni × nk) × (nk × nj) → (ni × nj)
 * ================================================================ */
    /* Vector loop limit for nj (bytes) */
    movq    %r13, %rax
    andq    $-4, %rax
    shlq    $3, %rax          /* rax = (nj & ~3) * 8 */

    movq    %r10, %rcx        /* row_E  = E_base */
    /* row_A_base stays in %r11 (A_base) */
    /* B_base is in memory at 8(%rsp) */

    xorq    %rdi, %rdi        /* i = 0 */
.L_i_loop1:
    /* Reset row_B to B_base for this i */
    movq    8(%rsp), %r9

    /* Zero row_E (nj elements) */
    xorq    %rbp, %rbp
.L_zero_vec1:
    vmovupd %ymm0, (%rcx,%rbp)
    addq    $32, %rbp
    cmpq    %rax, %rbp
    jne     .L_zero_vec1
    movq    %rax, %rbp
    shrq    $3, %rbp          /* element index */
.L_zero_scalar1:
    cmpq    %r13, %rbp
    jge     .L_zero_done1
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rbp,8)
    incq    %rbp
    jmp     .L_zero_scalar1
.L_zero_done1:

    /* Middle loop over k (0 … nk-1) */
    xorq    %rsi, %rsi        /* k = 0 */
.L_k_loop1:
    /* Broadcast A[i*nk + k] */
    vbroadcastsd (%r11,%rsi,8), %ymm1

    /* Inner vector loop over j (step 4) */
    xorq    %rbp, %rbp
.L_j_vec_loop1:
    vmovupd (%r9,%rbp), %ymm2
    vmovupd (%rcx,%rbp), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rcx,%rbp)
    addq    $32, %rbp
    cmpq    %rax, %rbp
    jne     .L_j_vec_loop1

    /* Scalar remainder for j */
    movq    %rax, %rbp
    shrq    $3, %rbp
.L_j_scalar_loop1:
    cmpq    %r13, %rbp
    jge     .L_j_scalar_done1
    vmovsd  (%r9,%rbp,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%rbp,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%rcx,%rbp,8)
    incq    %rbp
    jmp     .L_j_scalar_loop1
.L_j_scalar_done1:

    /* Next k */
    incq    %rsi
    cmpq    %r14, %rsi
    jge     .L_k_done1
    leaq    (%r9,%r13,8), %r9     /* row_B += nj*8 */
    jmp     .L_k_loop1
.L_k_done1:

    /* Next i */
    leaq    (%rcx,%r13,8), %rcx   /* row_E += nj*8 */
    leaq    (%r11,%r14,8), %r11   /* row_A_base += nk*8 */
    incq    %rdi
    cmpq    %r12, %rdi
    jne     .L_i_loop1

/* ================================================================
 * 2)  F = C * D      (nj × nm) × (nm × nl) → (nj × nl)
 * ================================================================ */
    /* Restore C_base, D_base */
    movq    16(%rsp), %rax        /* C_base */
    movq    0(%rsp),  %rcx        /* D_base */

    /* Vector limit for nl (bytes) in %r9 */
    movq    %r15, %r9
    andq    $-4, %r9
    shlq    $3, %r9

    movq    %r8, %r11             /* row_F = F_base */
    /* row_C_base in %rax, row_D_base in %rcx */

    xorq    %rdi, %rdi            /* i = 0 (over nj) */
.L_i_loop2:
    /* Reset row_D to D_base for this i */
    movq    0(%rsp), %rcx

    /* Zero row_F (nl elements) */
    xorq    %rbp, %rbp
.L_zero_vec2:
    vmovupd %ymm0, (%r11,%rbp)
    addq    $32, %rbp
    cmpq    %r9, %rbp
    jne     .L_zero_vec2
    movq    %r9, %rbp
    shrq    $3, %rbp
.L_zero_scalar2:
    cmpq    %r15, %rbp
    jge     .L_zero_done2
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rbp,8)
    incq    %rbp
    jmp     .L_zero_scalar2
.L_zero_done2:

    /* Middle loop over k (0 … nm-1) */
    xorq    %rsi, %rsi            /* k = 0 */
.L_k_loop2:
    /* Broadcast C[i*nm + k] */
    vbroadcastsd (%rax,%rsi,8), %ymm1

    /* Inner vector loop over j (step 4) */
    xorq    %rbp, %rbp
.L_j_vec_loop2:
    vmovupd (%rcx,%rbp), %ymm2
    vmovupd (%r11,%rbp), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r11,%rbp)
    addq    $32, %rbp
    cmpq    %r9, %rbp
    jne     .L_j_vec_loop2

    /* Scalar remainder */
    movq    %r9, %rbp
    shrq    $3, %rbp
.L_j_scalar_loop2:
    cmpq    %r15, %rbp
    jge     .L_j_scalar_done2
    vmovsd  (%rcx,%rbp,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rbp,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%r11,%rbp,8)
    incq    %rbp
    jmp     .L_j_scalar_loop2
.L_j_scalar_done2:

    /* Next k */
    incq    %rsi
    cmpq    %rbx, %rsi
    jge     .L_k_done2
    leaq    (%rcx,%r15,8), %rcx   /* row_D += nl*8 */
    jmp     .L_k_loop2
.L_k_done2:

    /* Next i */
    leaq    (%rax,%rbx,8), %rax   /* row_C_base += nm*8 */
    leaq    (%r11,%r15,8), %r11   /* row_F += nl*8 */
    incq    %rdi
    cmpq    %r13, %rdi
    jne     .L_i_loop2

/* ================================================================
 * 3)  G = E * F      (ni × nj) × (nj × nl) → (ni × nl)
 * ================================================================ */
    /* Bases: E in %r10, F in %r8, G in %rdx */
    /* Vector limit for nl (bytes) in %rax */
    movq    %r15, %rax
    andq    $-4, %rax
    shlq    $3, %rax

    movq    %r10, %r11            /* row_E = E_base */
    movq    %rdx, %rcx            /* row_G = G_base */
    /* F_base stays in %r8 */

    xorq    %rdi, %rdi            /* i = 0 (over ni) */
.L_i_loop3:
    /* Zero row_G (nl elements) */
    xorq    %rbp, %rbp
.L_zero_vec3:
    vmovupd %ymm0, (%rcx,%rbp)
    addq    $32, %rbp
    cmpq    %rax, %rbp
    jne     .L_zero_vec3
    movq    %rax, %rbp
    shrq    $3, %rbp
.L_zero_scalar3:
    cmpq    %r15, %rbp
    jge     .L_zero_done3
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rbp,8)
    incq    %rbp
    jmp     .L_zero_scalar3
.L_zero_done3:

    /* Middle loop over k (0 … nj-1) */
    xorq    %rsi, %rsi            /* k = 0 */
    movq    %r8, %r9              /* row_F = F_base */
.L_k_loop3:
    /* Broadcast E[i*nj + k] */
    vbroadcastsd (%r11,%rsi,8), %ymm1

    /* Inner vector loop over j (step 4) */
    xorq    %rbp, %rbp
.L_j_vec_loop3:
    vmovupd (%r9,%rbp), %ymm2
    vmovupd (%rcx,%rbp), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rcx,%rbp)
    addq    $32, %rbp
    cmpq    %rax, %rbp
    jne     .L_j_vec_loop3

    /* Scalar remainder */
    movq    %rax, %rbp
    shrq    $3, %rbp
.L_j_scalar_loop3:
    cmpq    %r15, %rbp
    jge     .L_j_scalar_done3
    vmovsd  (%r9,%rbp,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%rbp,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%rcx,%rbp,8)
    incq    %rbp
    jmp     .L_j_scalar_loop3
.L_j_scalar_done3:

    /* Next k */
    incq    %rsi
    cmpq    %r13, %rsi
    jge     .L_k_done3
    leaq    (%r9,%r15,8), %r9     /* row_F += nl*8 */
    jmp     .L_k_loop3
.L_k_done3:

    /* Next i */
    leaq    (%r11,%r13,8), %r11   /* row_E += nj*8 */
    leaq    (%rcx,%r15,8), %rcx   /* row_G += nl*8 */
    incq    %rdi
    cmpq    %r12, %rdi
    jne     .L_i_loop3

/* ---------- Epilogue ------------------------------------------ */
    addq    $32, %rsp             /* deallocate spilled bases */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
