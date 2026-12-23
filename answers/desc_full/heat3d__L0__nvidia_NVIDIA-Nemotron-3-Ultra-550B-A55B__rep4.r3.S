.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ------------------- Prologue ------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp         /* Allocate space for loop constants */

    /* ------------------- Arguments ------------------- */
    movq    %rdi, %r14        /* tsteps */
    movq    %rsi, %r15        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* ------------------- Constants ------------------- */
    vmovapd c_0_125(%rip), %ymm14
    vmovapd c_0_25(%rip),  %ymm15

    /* ------------------- Strides ------------------- */
    movq    %r15, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    movq    %rax, %rbx        /* stride_i = n*n*8 */

    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, %rbp        /* stride_j = n*8 */

    /* ------------------- Loop limits ------------------- */
    movq    %r15, %rax
    decq    %rax
    movq    %rax, 0(%rsp)     /* limit = n-1 */

    movq    %r15, %rax
    subq    $2, %rax
    andq    $-4, %rax
    salq    $3, %rax
    addq    $8, %rax
    movq    %rax, 8(%rsp)     /* vec_end_offset */

    movq    %r15, %rax
    subq    $2, %rax
    salq    $3, %rax
    movq    %rax, 16(%rsp)    /* scalar_limit_offset */

    /* ==================== TIMESTEP LOOP ==================== */
.tstep_loop:
    /* ----- First half-step: B from A ----- */
    movq    %r12, %r8         /* src = A */
    movq    %r13, %r9         /* dst = B */
    call    .do_half_step

    /* ----- Second half-step: A from B ----- */
    movq    %r13, %r8         /* src = B */
    movq    %r12, %r9         /* dst = A */
    call    .do_half_step

    decq    %r14
    jnz     .tstep_loop

    /* ------------------- Epilogue ------------------- */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ==================== HALF-STEP SUBROUTINE ==================== */
/* %r8 = src base, %r9 = dst base */
/* %rbx = stride_i, %rbp = stride_j, %r15 = n */
/* Stack: 0(%rsp)=limit, 8(%rsp)=vec_end, 16(%rsp)=scalar_limit */
/* Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r10, %r11, %ymm0-%ymm1 */
.align 16
.do_half_step:
    /* i-loop: i = 1 .. n-2 */
    leaq    (%r8,%rbx), %rsi      /* center_base_i = src + stride_i */
    leaq    (%r9,%rbx), %rdi      /* dst_base_i = dst + stride_i */
    movq    $1, %r10              /* i = 1 */

.i_loop:
    /* Save center_base_i and dst_base_i for next i iteration */
    pushq   %rsi
    pushq   %rdi

    /* j-loop: j = 1 .. n-2 */
    /* Initialize pointers for j=1 */
    leaq    (%rsi,%rbp), %rax     /* C_curr = center_base_i + stride_j */
    leaq    (%rax,%rbp), %rcx     /* C_next = C_curr + stride_j */
    movq    %rsi, %rdx            /* C_prev = center_base_i */
    leaq    (%rax,%rbx), %r11     /* Iplus_curr = C_curr + stride_i */
    leaq    (%rax,-%rbx), %r8     /* Iminus_curr = C_curr - stride_i */
    leaq    (%rdi,%rbp), %r9      /* Dst_curr = dst_base_i + stride_j */

    /* Compute C_curr_end = center_base_i + (n-1)*stride_j */
    movq    %r15, %rsi
    decq    %rsi                  /* n-1 */
    imulq   %rbp, %rsi            /* (n-1)*stride_j */
    popq    %rdi                  /* Restore center_base_i to %rdi */
    addq    %rsi, %rdi            /* C_curr_end = center_base_i + (n-1)*stride_j */
    popq    %rsi                  /* Restore dst_base_i to %rsi */
    pushq   %rdi                  /* Save C_curr_end */

.j_loop:
    /* ----- k vector loop ----- */
    /* Move pointers to k-loop registers */
    movq    %rax, %rdi            /* C_curr -> %rdi */
    movq    %rcx, %rsi            /* C_next -> %rsi */
    movq    %rdx, %rcx            /* C_prev -> %rcx */
    movq    %r11, %rdx            /* Iplus_curr -> %rdx */
    movq    %r8, %r8              /* Iminus_curr -> %r8 (already) */
    movq    %r9, %r9              /* Dst_curr -> %r9 (already) */
    movq    $8, %r10              /* k_offset = 8 */
    movq    8(%rsp), %r11         /* vec_end_offset -> %r11 */
    movq    16(%rsp), %rax        /* scalar_limit_offset -> %rax */

.k_vec_loop:
    cmpq    %r11, %r10
    jge     .k_scalar_loop

    vmovupd (%rdi,%r10), %ymm0            /* center */
    vmovupd (%rdx,%r10), %ymm1            /* iplus */
    vaddpd  (%r8,%r10), %ymm1, %ymm1      /* + iminus */
    vaddpd  (%rsi,%r10), %ymm1, %ymm1     /* + jplus */
    vaddpd  (%rcx,%r10), %ymm1, %ymm1     /* + jminus */
    vaddpd  8(%rdi,%r10), %ymm1, %ymm1    /* + kplus */
    vaddpd  -8(%rdi,%r10), %ymm1, %ymm1   /* + kminus */
    vmulpd  %ymm14, %ymm1, %ymm1          /* *0.125 */
    vmulpd  %ymm15, %ymm0, %ymm0          /* center *0.25 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10)             /* store to dst */
    addq    $32, %r10
    jmp     .k_vec_loop

.k_scalar_loop:
    cmpq    %rax, %r10
    jg      .k_scalar_done

    vmovsd  (%rdi,%r10), %xmm0
    vmovsd  (%rdx,%r10), %xmm1
    vaddsd  (%r8,%r10), %xmm1, %xmm1
    vaddsd  (%rsi,%r10), %xmm1, %xmm1
    vaddsd  (%rcx,%r10), %xmm1, %xmm1
    vaddsd  8(%rdi,%r10), %xmm1, %xmm1
    vaddsd  -8(%rdi,%r10), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10)
    addq    $8, %r10
    jmp     .k_scalar_loop

.k_scalar_done:
    /* ----- Update pointers for next j ----- */
    /* C_prev = C_curr */
    movq    %rdi, %rcx
    /* C_curr = C_next */
    movq    %rsi, %rdi
    /* C_next += stride_j */
    addq    %rbp, %rsi
    /* Iplus_curr += stride_j */
    addq    %rbp, %rdx
    /* Iminus_curr += stride_j */
    addq    %rbp, %r8
    /* Dst_curr += stride_j */
    addq    %rbp, %r9

    /* Check if C_curr reached C_curr_end */
    cmpq    (%rsp), %rdi        /* Compare with C_curr_end on stack */
    jne     .j_loop

    /* ----- Next i ----- */
    popq    %rax                /* Pop C_curr_end */
    popq    %rsi                /* Restore center_base_i */
    popq    %rdi                /* Restore dst_base_i */
    addq    %rbx, %rsi          /* center_base_i += stride_i */
    addq    %rbx, %rdi          /* dst_base_i += stride_i */
    incq    %r10                /* i++ */
    cmpq    0(%rsp), %r10       /* Compare with limit (n-1) */
    jne     .i_loop

    ret

.size heat3d, .-heat3d
