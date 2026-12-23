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

    /* Move register arguments to callee-saved registers */
    movq    %rdi, %rbp            /* ni */
    movq    %rsi, %rbx            /* nj */
    movq    %rdx, %r12            /* nk */
    movq    %rcx, %r13            /* nl */
    movq    %r8,  %r14            /* tmp */
    movq    %r9,  %r15            /* A */

    /* Load stack arguments: B, C, D.
       After 6 pushes (48 bytes) and subq $16 (16 bytes), rsp = entry_rsp - 64.
       Stack args: B at entry_rsp+8 = rsp+72, C at entry_rsp+16 = rsp+80, D at entry_rsp+24 = rsp+88. */
    movq    72(%rsp), %r10        /* B */
    movq    80(%rsp), %r11        /* C */
    movq    88(%rsp), %r8         /* D */

    /* Outer loop counter i in r9 */
    xorq    %r9, %r9              /* i = 0 */

    /* Precompute nj_vec4 = (nj / 4) * 4 in r11 (C not used in step 1) */
    movq    %rbx, %r11
    andq    $-4, %r11             /* nj_vec4 */

/* ====================== Step 1: tmp = alpha * A * B ====================== */
    /* Initialize row pointers */
    movq    %r14, %rdi            /* tmp_row = tmp */
    movq    %r15, %rsi            /* A_row = A */

.Lstep1_i_loop:
    cmpq    %rbp, %r9
    jge     .Lstep1_done

    /* Zero tmp_row (vector part) */
    xorq    %rax, %rax            /* element index = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq    %r11, %rax
    jge     .Lzero_vec_done
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_vec_done:
    /* Zero remainder (scalar) */
    cmpq    %rbx, %rax
    jge     .Lzero_rem_done
.Lzero_rem:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lzero_rem
.Lzero_rem_done:

    /* k loop */
    movq    %r10, %rdx            /* B_row = B */
    xorq    %rcx, %rcx            /* k = 0 */
.Lk_loop:
    cmpq    %r12, %rcx
    jge     .Lk_loop_done

    /* Load a = A_row[k] and broadcast */
    vmovsd  (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Vectorized j loop */
    xorq    %rax, %rax            /* element index = 0 */
.Lj_vec:
    cmpq    %r11, %rax
    jge     .Lj_vec_done
    vmovupd (%rdi,%rax,8), %ymm0      /* load tmp_row[j] */
    vmovupd (%rdx,%rax,8), %ymm2      /* load B_row[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* tmp = a*B + tmp */
    vmovupd %ymm0, (%rdi,%rax,8)      /* store tmp_row[j] */
    addq    $4, %rax
    jmp     .Lj_vec
.Lj_vec_done:
    /* Remainder j loop */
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
    lea     (%rdx,%rbx,8), %rdx   /* B_row += nj*8 */
    jmp     .Lk_loop
.Lk_loop_done:

    /* Multiply tmp_row by alpha */
    movsd   0(%rsp), %xmm3        /* alpha */
    vbroadcastsd %xmm3, %ymm3
    xorq    %rax, %rax
.Lalpha_vec:
    cmpq    %r11, %rax
    jge     .Lalpha_vec_done
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lalpha_vec
.Lalpha_vec_done:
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
    lea     (%rdi,%rbx,8), %rdi   /* tmp_row += nj*8 */
    lea     (%rsi,%r12,8), %rsi   /* A_row += nk*8 */
    incq    %r9
    jmp     .Lstep1_i_loop
.Lstep1_done:

/* ====================== Step 2: D = beta*D + tmp*C ====================== */
    /* Precompute nl_vec4 = (nl / 4) * 4 in r10 (B not used in step 2) */
    movq    %r13, %r10
    andq    $-4, %r10             /* nl_vec4 */

    /* Reload C from stack (since r11 was overwritten with nj_vec4) */
    movq    80(%rsp), %r11        /* C */

    /* Initialize row pointers */
    movq    %r14, %rdi            /* tmp_row = tmp */
    movq    %r8,  %rsi            /* D_row = D */
    xorq    %r9, %r9              /* i = 0 */

.Lstep2_i_loop:
    cmpq    %rbp, %r9
    jge     .Lstep2_done

    /* Scale D_row by beta */
    movsd   8(%rsp), %xmm3        /* beta */
    vbroadcastsd %xmm3, %ymm3
    xorq    %rax, %rax
.Lbeta_vec:
    cmpq    %r10, %rax
    jge     .Lbeta_vec_done
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lbeta_vec
.Lbeta_vec_done:
    cmpq    %r13, %rax
    jge     .Lbeta_rem_done
.Lbeta_rem:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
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
    cmpq    %r10, %rax
    jge     .Lj_vec2_done
    vmovupd (%rsi,%rax,8), %ymm0      /* load D_row[j] */
    vmovupd (%rdx,%rax,8), %ymm2      /* load C_row[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* D = t*C + D */
    vmovupd %ymm0, (%rsi,%rax,8)      /* store D_row[j] */
    addq    $4, %rax
    jmp     .Lj_vec2
.Lj_vec2_done:
    /* Remainder j loop */
    cmpq    %r13, %rax
    jge     .Lj_rem2_done
.Lj_rem2:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lj_rem2
.Lj_rem2_done:

    /* Next k */
    incq    %rcx
    lea     (%rdx,%r13,8), %rdx   /* C_row += nl*8 */
    jmp     .Lk_loop2
.Lk_loop2_done:

    /* Next i */
    lea     (%rdi,%rbx,8), %rdi   /* tmp_row += nj*8 */
    lea     (%rsi,%r13,8), %rsi   /* D_row += nl*8 */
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
