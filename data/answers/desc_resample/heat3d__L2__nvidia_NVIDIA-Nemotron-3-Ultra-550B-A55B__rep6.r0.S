.section .rodata
.align 32
const_6_vec:
    .double 6.0, 6.0, 6.0, 6.0
const_0_125_vec:
    .double 0.125, 0.125, 0.125, 0.125
const_6_scalar:
    .double 6.0
const_0_125_scalar:
    .double 0.125

.section .text
.globl heat3d

.macro UPDATE_KERNEL src_reg, dst_reg
    /* Load n-2 limit for i/j loops */
    mov rdi, [rsp]                /* n_minus_2 */

    /* i loop: 1 <= i <= n-2 */
    mov r10, 1
.L_i_loop_\@:
    cmp r10, rdi
    jg .L_end_i_loop_\@

    /* j loop: 1 <= j <= n-2 */
    mov r11, 1
.L_j_loop_\@:
    cmp r11, rdi
    jg .L_end_j_loop_\@

    /* Compute base pointers for this (i,j) */
    lea r8, [\src_reg + r10*r14 + r11*r13]   /* base_src */
    lea r9, [\dst_reg + r10*r14 + r11*r13]   /* base_dst */

    /* Load vector and scalar k limits */
    mov rdx, [rsp+8]              /* vector_limit = n-5 */
    mov rcx, [rsp+16]             /* scalar_limit = n-2 */

    /* Save registers that will be reused in k-loop */
    push rdi                      /* save n_minus_2 */
    push r10                      /* save i */
    push r11                      /* save j */

    /* Precompute neighbor base pointers (i±, j±) */
    lea rdi, [r8 + r14]           /* base_i_plus  */
    lea rax, [r8 - r14]           /* base_i_minus */
    lea r10, [r8 + r13]           /* base_j_plus  */
    lea r11, [r8 - r13]           /* base_j_minus */

    /* k counter */
    mov rsi, 1

    /* Vectorized k loop (step 4) */
.L_k_vec_loop_\@:
    cmp rsi, rdx
    jg .L_k_scalar_loop_\@

    vmovupd ymm0, [r8 + rsi*8]            /* center */
    vmovapd ymm7, ymm0                    /* save center */
    vmovupd ymm1, [rdi + rsi*8]           /* i_plus */
    vmovupd ymm2, [rax + rsi*8]           /* i_minus */
    vmovupd ymm3, [r10 + rsi*8]           /* j_plus */
    vmovupd ymm4, [r11 + rsi*8]           /* j_minus */
    vmovupd ymm5, [r8 + rsi*8 - 8]        /* k_minus */
    vmovupd ymm6, [r8 + rsi*8 + 8]        /* k_plus */

    vaddpd ymm1, ymm1, ymm2
    vaddpd ymm1, ymm1, ymm3
    vaddpd ymm1, ymm1, ymm4
    vaddpd ymm1, ymm1, ymm5
    vaddpd ymm1, ymm1, ymm6               /* sum of 6 neighbors */
    vmulpd ymm0, ymm0, ymm14              /* 6 * center */
    vsubpd ymm1, ymm1, ymm0               /* sum - 6*center */
    vmulpd ymm1, ymm1, ymm15              /* * 0.125 */
    vaddpd ymm1, ymm1, ymm7               /* + center */
    vmovupd [r9 + rsi*8], ymm1            /* store */

    add rsi, 4
    jmp .L_k_vec_loop_\@

    /* Scalar k loop for remainder */
.L_k_scalar_loop_\@:
    cmp rsi, rcx
    jg .L_end_k_loop_\@

    movsd xmm0, [r8 + rsi*8]              /* center */
    movsd xmm7, xmm0                      /* save center */
    mulsd xmm0, [rel const_6_scalar]      /* 6 * center */
    movsd xmm1, [rdi + rsi*8]             /* i_plus */
    addsd xmm1, [rax + rsi*8]             /* i_minus */
    addsd xmm1, [r10 + rsi*8]             /* j_plus */
    addsd xmm1, [r11 + rsi*8]             /* j_minus */
    addsd xmm1, [r8 + rsi*8 - 8]          /* k_minus */
    addsd xmm1, [r8 + rsi*8 + 8]          /* k_plus */
    subsd xmm1, xmm0                      /* sum - 6*center */
    mulsd xmm1, [rel const_0_125_scalar]  /* * 0.125 */
    addsd xmm1, xmm7                      /* + center */
    movsd [r9 + rsi*8], xmm1              /* store */

    add rsi, 1
    jmp .L_k_scalar_loop_\@

.L_end_k_loop_\@:
    pop r11
    pop r10
    pop rdi

    inc r11
    jmp .L_j_loop_\@

.L_end_j_loop_\@:
    inc r10
    jmp .L_i_loop_\@

.L_end_i_loop_\@:
.endm

heat3d:
    /* Save callee-saved registers */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    mov r15, rdi            /* tsteps */
    mov r12, rsi            /* n */
    mov rbx, rdx            /* A */
    mov rbp, rcx            /* B */

    /* Compute strides */
    mov r13, r12            /* stride_j = n */
    mov rax, r12
    imul rax, r12           /* rax = n*n */
    mov r14, rax            /* stride_i = n*n */

    /* Stack space for limits: n_minus_2, vector_limit, scalar_limit */
    sub rsp, 24
    mov rax, r12
    sub rax, 2
    mov [rsp], rax          /* n_minus_2 */
    mov rax, r12
    sub rax, 5
    mov [rsp+8], rax        /* vector_limit */
    mov rax, r12
    sub rax, 2
    mov [rsp+16], rax       /* scalar_limit */

    /* Load constants into YMM registers */
    vmovapd ymm14, [rel const_6_vec]
    vmovapd ymm15, [rel const_0_125_vec]

    /* Time-step loop */
    test r15, r15
    jz .L_end_tsteps
.L_tsteps_loop:
    /* A -> B */
    UPDATE_KERNEL rbx, rbp
    /* B -> A */
    UPDATE_KERNEL rbp, rbx

    dec r15
    jnz .L_tsteps_loop

.L_end_tsteps:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
