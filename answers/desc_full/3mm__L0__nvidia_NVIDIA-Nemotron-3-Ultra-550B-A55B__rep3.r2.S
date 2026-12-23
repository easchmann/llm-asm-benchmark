.section .text
.align 16
.globl mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
       Stack arguments (after 6 pushes, rsp+56..rsp+96): A, B, F, C, D, G */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* nl */
    movq    %r8,  %rbx      /* nm */
    /* r9 = E (keep) */

    movq    56(%rsp), %r10  /* A */
    movq    64(%rsp), %r11  /* B */
    movq    72(%rsp), %rdi  /* F */
    movq    80(%rsp), %rsi  /* C */
    movq    88(%rsp), %rdx  /* D */
    movq    96(%rsp), %rcx  /* G */

    /* ---------- Phase 1: E = A * B (ni x nk) * (nk x nj) -> (ni x nj) ---------- */
    /* Save pointers needed later: E_base, F, C, D, G, nl */
    pushq   %r9             /* E_base */
    pushq   %rdi            /* F */
    pushq   %rsi            /* C */
    pushq   %rdx            /* D */
    pushq   %rcx            /* G */
    pushq   %r15            /* nl */

    /* Strides */
    movq    %r14, %r8
    salq    $3, %r8         /* stride_A = nk*8 */
    movq    %r13, %r15
    salq    $3, %r15        /* stride_B = stride_E = nj*8 */

    /* r10 = A_i_ptr, r11 = B_base, r9 = E_i_ptr */
    xorq    %rdi, %rdi      /* i = 0 */
.L_i_loop1:
    cmpq    %r12, %rdi
    jge     .L_i_loop1_end

    /* Vectorized loop over chunks of 16 columns (128 bytes) */
    movq    %r13, %rax      /* nj */
    shrq    $4, %rax        /* num_chunks = nj / 16 */
    salq    $7, %rax        /* chunk_limit = num_chunks * 128 */
    xorq    %rsi, %rsi      /* j_chunk (byte offset) */
.L_j_chunk_loop1:
    cmpq    %rax, %rsi
    jge     .L_j_chunk_loop1_end

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    leaq    (%r11, %rsi), %rcx   /* B_row_ptr = B_base + j_chunk */

    xorq    %rdx, %rdx      /* k = 0 */
.L_k_loop1:
    cmpq    %r14, %rdx
    jge     .L_k_loop1_end

    vmovsd  (%r10, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    vmovupd (%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 96(%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    %r15, %rcx      /* next row of B */
    incq    %rdx
    jmp     .L_k_loop1
.L_k_loop1_end:

    vmovupd %ymm0, (%r9, %rsi)
    vmovupd %ymm1, 32(%r9, %rsi)
    vmovupd %ymm2, 64(%r9, %rsi)
    vmovupd %ymm3, 96(%r9, %rsi)

    addq    $128, %rsi
    jmp     .L_j_chunk_loop1
.L_j_chunk_loop1_end:

    /* Remainder columns (nj % 16) */
    movq    %rsi, %rax
    sarq    $3, %rax                /* full_cols = j_chunk / 8 */
    movq    %r13, %rdx              /* nj */
    subq    %rax, %rdx              /* rem = nj - full_cols */
    jz      .L_rem_done1

    movq    %rax, %rsi              /* column index */
.L_rem_col_loop1:
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r11, %rsi, 8), %rcx   /* B_col_ptr = B_base + col*8 */
    xorq    %rax, %rax
.L_rem_k_loop1:
    cmpq    %r14, %rax
    jge     .L_rem_k_loop1_end
    vmovsd  (%r10, %rax, 8), %xmm1
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r15, %rcx              /* next row */
    incq    %rax
    jmp     .L_rem_k_loop1
.L_rem_k_loop1_end:
    vmovsd  %xmm0, (%r9, %rsi, 8)
    incq    %rsi
    decq    %rdx
    jnz     .L_rem_col_loop1
.L_rem_done1:

    addq    %r8, %r10               /* A_i_ptr += stride_A */
    addq    %r15, %r9               /* E_i_ptr += stride_E */
    incq    %rdi
    jmp     .L_i_loop1
.L_i_loop1_end:

    /* Restore saved pointers */
    popq    %r15                    /* nl */
    popq    %rcx                    /* G */
    popq    %rdx                    /* D */
    popq    %rsi                    /* C */
    popq    %rdi                    /* F */
    popq    %r9                     /* E_base */

    /* ---------- Phase 2: F = C * D (nj x nm) * (nm x nl) -> (nj x nl) ---------- */
    /* Save G and F_base */
    pushq   %rcx                    /* G */
    pushq   %rdi                    /* F_base */

    /* Strides */
    movq    %rbx, %r8
    salq    $3, %r8                 /* stride_C = nm*8 */
    movq    %r15, %r14
    salq    $3, %r14                /* stride_D = stride_F = nl*8 */

    /* r10 = C_i_ptr, r11 = D_base, rdi = F_i_ptr */
    movq    %rsi, %r10              /* C_base */
    movq    %rdx, %r11              /* D_base */
    /* rdi already F_base */

    xorq    %rax, %rax              /* i = 0 */
.L_i_loop2:
    cmpq    %r13, %rax
    jge     .L_i_loop2_end

    /* Vectorized loop over chunks of 16 columns (nl) */
    movq    %r15, %rdx              /* nl */
    shrq    $4, %rdx
    salq    $7, %rdx                /* chunk_limit in rdx */
    xorq    %rsi, %rsi              /* j_chunk (byte offset) */
.L_j_chunk_loop2:
    cmpq    %rdx, %rsi
    jge     .L_j_chunk_loop2_end

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    leaq    (%r11, %rsi), %rcx      /* D_row_ptr */

    xorq    %rdx, %rdx              /* k = 0 (overwrites chunk_limit, but we don't need it inside) */
.L_k_loop2:
    cmpq    %rbx, %rdx
    jge     .L_k_loop2_end

    vmovsd  (%r10, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    vmovupd (%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 96(%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    %r14, %rcx
    incq    %rdx
    jmp     .L_k_loop2
.L_k_loop2_end:

    vmovupd %ymm0, (%rdi, %rsi)
    vmovupd %ymm1, 32(%rdi, %rsi)
    vmovupd %ymm2, 64(%rdi, %rsi)
    vmovupd %ymm3, 96(%rdi, %rsi)

    addq    $128, %rsi
    jmp     .L_j_chunk_loop2
.L_j_chunk_loop2_end:

    /* Remainder columns */
    movq    %rsi, %rcx
    sarq    $3, %rcx                /* full_cols */
    movq    %r15, %rdx              /* nl */
    subq    %rcx, %rdx              /* rem */
    jz      .L_rem_done2

    movq    %rcx, %rsi              /* column index */
.L_rem_col_loop2:
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r11, %rsi, 8), %rcx   /* D_col_ptr */
    xorq    %rax, %rax
.L_rem_k_loop2:
    cmpq    %rbx, %rax
    jge     .L_rem_k_loop2_end
    vmovsd  (%r10, %rax, 8), %xmm1
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r14, %rcx
    incq    %rax
    jmp     .L_rem_k_loop2
.L_rem_k_loop2_end:
    vmovsd  %xmm0, (%rdi, %rsi, 8)
    incq    %rsi
    decq    %rdx
    jnz     .L_rem_col_loop2
.L_rem_done2:

    addq    %r8, %r10               /* C_i_ptr += stride_C */
    addq    %r14, %rdi              /* F_i_ptr += stride_F */
    incq    %rax
    jmp     .L_i_loop2
.L_i_loop2_end:

    /* Restore G and F_base */
    popq    %r10                    /* F_base */
    popq    %rcx                    /* G */

    /* ---------- Phase 3: G = E * F (ni x nj) * (nj x nl) -> (ni x nl) ---------- */
    /* Strides */
    movq    %r13, %r8
    salq    $3, %r8                 /* stride_E = nj*8 */
    movq    %r15, %r14
    salq    $3, %r14                /* stride_F = stride_G = nl*8 */

    /* r9 = E_i_ptr, r10 = F_base, rcx = G_i_ptr */
    xorq    %rax, %rax              /* i = 0 */
.L_i_loop3:
    cmpq    %r12, %rax
    jge     .L_i_loop3_end

    /* Vectorized loop over chunks of 16 columns (nl) */
    movq    %r15, %rdx              /* nl */
    shrq    $4, %rdx
    salq    $7, %rdx                /* chunk_limit in rdx */
    xorq    %rsi, %rsi              /* j_chunk (byte offset) */
.L_j_chunk_loop3:
    cmpq    %rdx, %rsi
    jge     .L_j_chunk_loop3_end

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    leaq    (%r10, %rsi), %rdi      /* F_row_ptr */

    xorq    %rdx, %rdx              /* k = 0 */
.L_k_loop3:
    cmpq    %r13, %rdx
    jge     .L_k_loop3_end

    vmovsd  (%r9, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    vmovupd (%rdi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rdi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rdi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 96(%rdi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    %r14, %rdi
    incq    %rdx
    jmp     .L_k_loop3
.L_k_loop3_end:

    vmovupd %ymm0, (%rcx, %rsi)
    vmovupd %ymm1, 32(%rcx, %rsi)
    vmovupd %ymm2, 64(%rcx, %rsi)
    vmovupd %ymm3, 96(%rcx, %rsi)

    addq    $128, %rsi
    jmp     .L_j_chunk_loop3
.L_j_chunk_loop3_end:

    /* Remainder columns */
    movq    %rsi, %rdi
    sarq    $3, %rdi                /* full_cols */
    movq    %r15, %rdx              /* nl */
    subq    %rdi, %rdx              /* rem */
    jz      .L_rem_done3

    movq    %rdi, %rsi              /* column index */
.L_rem_col_loop3:
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r10, %rsi, 8), %rdi   /* F_col_ptr */
    xorq    %rax, %rax
.L_rem_k_loop3:
    cmpq    %r13, %rax
    jge     .L_rem_k_loop3_end
    vmovsd  (%r9, %rax, 8), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r14, %rdi
    incq    %rax
    jmp     .L_rem_k_loop3
.L_rem_k_loop3_end:
    vmovsd  %xmm0, (%rcx, %rsi, 8)
    incq    %rsi
    decq    %rdx
    jnz     .L_rem_col_loop3
.L_rem_done3:

    addq    %r8, %r9                /* E_i_ptr += stride_E */
    addq    %r14, %rcx              /* G_i_ptr += stride_G */
    incq    %rax
    jmp     .L_i_loop3
.L_i_loop3_end:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
