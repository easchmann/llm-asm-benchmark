/* mm2.S - Matrix multiplication: tmp = alpha*A*B; D = beta*D + tmp*C */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

.section .text
.balign 16
.globl mm2
.type mm2, @function

mm2:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate 16 bytes on stack for alpha and beta */
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)        /* alpha */
    movsd   %xmm1, 8(%rsp)        /* beta */

    /* Load stack arguments: B, C, D.
       After 6 pushes (48 bytes) and subq $16 (16 bytes), rsp = entry_rsp - 64.
       Stack args: B at entry_rsp+8 = rsp+72, C at entry_rsp+16 = rsp+80, D at entry_rsp+24 = rsp+88. */
    movq    72(%rsp), %r10        /* B */
    movq    80(%rsp), %r11        /* C */
    movq    88(%rsp), %r12        /* D (original %r12 saved on stack) */

    /* Move register arguments to callee-saved registers */
    movq    %rdi, %rbp            /* ni */
    movq    %rsi, %rbx            /* nj */
    movq    %rdx, %r13            /* nk */
    movq    %rcx, %r14            /* nl */
    movq    %r8,  %r15            /* tmp */
    /* A remains in %r9 (volatile) */

    /* Precompute nj_vec = nj / 4 */
    movq    %rbx, %r8
    shrq    $2, %r8

    /* Initialize row pointers for step 1 */
    movq    %r15, %rdi            /* tmp_row = tmp */
    movq    %r9,  %rsi            /* A_row = A */
    xorq    %r9,  %r9             /* i = 0 (reuse %r9 as loop counter) */

/* ====================== Step 1: tmp = alpha * A * B ====================== */
.Lstep1_i_loop:
    cmpq    %rbp, %r9
    jge     .Lstep1_done

    /* Zero tmp_row (vector part) */
    xorq    %rax, %rax            /* j_vec = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq    %r8, %rax
    jge     .Lzero_vec_done
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_vec_done:
    /* Zero remainder (scalar) */
    movq    %r8, %rdx
    shlq    $2, %rdx              /* rdx = nj_vec * 4 */
    cmpq    %rbx, %rdx
    jge     .Lzero_rem_done
.Lzero_rem:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .Lzero_rem
.Lzero_rem_done:

    /* k loop */
    movq    %r10, %rdx            /* B_row = B */
    xorq    %rcx, %rcx            /* k = 0 */
.Lk_loop:
    cmpq    %r13, %rcx
    jge     .Lk_loop_done

    /* Load a = A_row[k] and broadcast */
    vmovsd  (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Vectorized j loop */
    xorq    %rax, %rax            /* j_vec = 0 */
.Lj_vec:
    cmpq    %r8, %rax
    jge     .Lj_vec_done
    vmovupd (%rdi,%rax,8), %ymm0      /* load tmp_row[j] */
    vmovupd (%rdx,%rax,8), %ymm2      /* load B_row[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* tmp = a*B + tmp */
    vmovupd %ymm0, (%rdi,%rax,8)      /* store tmp_row[j] */
    addq    $4, %rax
    jmp     .Lj_vec
.Lj_vec_done:
    /* Remainder j loop */
    movq    %r8, %rax
    shlq    $2, %rax              /* rax = nj_vec * 4 */
    cmpq    %rbx, %rax
    jge     .Lj_rem_done
.Lj_rem:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lj_rem
.Lj_rem_done:

    /* Next k */
    incq    %rcx
    addq    %rbx, %rdx            /* B_row += nj */
    jmp     .Lk_loop
.Lk_loop_done:

    /* Multiply tmp_row by alpha */
    movsd   0(%rsp), %xmm3        /* alpha */
    vbroadcastsd %xmm3, %ymm3
    xorq    %rax, %rax
.Lalpha_vec:
    cmpq    %r8, %rax
    jge     .Lalpha_vec_done
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lalpha_vec
.Lalpha_vec_done:
    movq    %r8, %rax
    shlq    $2, %rax
    cmpq    %rbx, %rax
    jge     .Lalpha_rem_done
.Lalpha_rem:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lalpha_rem
.Lalpha_rem_done:

    /* Next i */
    addq    %rbx, %rdi            /* tmp_row += nj */
    addq    %r13, %rsi            /* A_row += nk */
    incq    %r9
    jmp     .Lstep1_i_loop
.Lstep1_done:

/* ====================== Step 2: D = beta*D + tmp*C ====================== */
    /* Precompute nl_vec = nl / 4 */
    movq    %r14, %r8
    shrq    $2, %r8

    /* Initialize row pointers */
    movq    %r15, %rdi            /* tmp_row = tmp */
    movq    %r12, %rsi            /* D_row = D */
    xorq    %r9,  %r9             /* i = 0 */

.Lstep2_i_loop:
    cmpq    %rbp, %r9
    jge     .Lstep2_done

    /* Scale D_row by beta */
    movsd   8(%rsp), %xmm3        /* beta */
    vbroadcastsd %xmm3, %ymm3
    xorq    %rax, %rax
.Lbeta_vec:
    cmpq    %r8, %rax
    jge     .Lbeta_vec_done
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lbeta_vec
.Lbeta_vec_done:
    movq    %r8, %rax
    shlq    $2, %rax
    cmpq    %r14, %rax
    jge     .Lbeta_rem_done
.Lbeta_rem:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %r14, %rax
    jl      .Lbeta_rem
.Lbeta_rem_done:

    /* k loop over nj */
    xorq    %rcx, %rcx            /* k = 0 */
    movq    %r11, %rdx            /* C_row = C */
.Lk_loop2:
    cmpq    %rbx, %rcx
    jge     .Lk_loop2_done

    /* Load t = tmp_row[k] and broadcast */
    vmovsd  (%rdi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Vectorized j loop over nl */
    xorq    %rax, %rax
.Lj_vec2:
    cmpq    %r8, %rax
    jge     .Lj_vec2_done
    vmovupd (%rsi,%rax,8), %ymm0      /* load D_row[j] */
    vmovupd (%rdx,%rax,8), %ymm2      /* load C_row[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* D = t*C + D */
    vmovupd %ymm0, (%rsi,%rax,8)      /* store D_row[j] */
    addq    $4, %rax
    jmp     .Lj_vec2
.Lj_vec2_done:
    /* Remainder j loop */
    movq    %r8, %rax
    shlq    $2, %rax
    cmpq    %r14, %rax
    jge     .Lj_rem2_done
.Lj_rem2:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %r14, %rax
    jl      .Lj_rem2
.Lj_rem2_done:

    /* Next k */
    incq    %rcx
    addq    %r14, %rdx            /* C_row += nl */
    jmp     .Lk_loop2
.Lk_loop2_done:

    /* Next i */
    addq    %rbx, %rdi            /* tmp_row += nj */
    addq    %r14, %rsi            /* D_row += nl */
    incq    %r9
    jmp     .Lstep2_i_loop
.Lstep2_done:

/* Epilogue */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
