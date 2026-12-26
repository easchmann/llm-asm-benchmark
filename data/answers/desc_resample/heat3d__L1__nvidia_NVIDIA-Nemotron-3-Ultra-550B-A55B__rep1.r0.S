.section .rodata
.align 32
const_0_125: .double 0.125
const_2_0:   .double 2.0

.text
.globl heat3d
.type heat3d, @function
heat3d:
    /* ---------- prologue ---------- */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8                 /* align stack to 16 bytes (48+8=56, need 8 more) */
    sub rsp, 80                /* local storage */
    /* Stack layout (relative to rsp after sub):
     *   0  : tsteps
     *   8  : n_minus_2
     *  16  : end_index
     *  24  : n8
     *  32  : im1_base
     *  40  : i_base
     *  48  : ip1_base
     *  56  : total_byte_offset
     *  64  : tail_count
     *  72  : temp_save_rsi
     */

    /* Save arguments */
    mov [rsp], rdi             /* tsteps */
    mov r14, rsi               /* n */
    mov r12, rdx               /* A */
    mov r13, rcx               /* B */

    /* Compute n_sq = n*n */
    mov rax, r14
    imul rax, r14
    mov r15, rax               /* n_sq */

    /* Load constants into YMM registers */
    vbroadcastsd ymm12, const_0_125(%rip)   /* 0.125 */
    vbroadcastsd ymm13, const_2_0(%rip)     /* 2.0 */

    /* Precompute values that depend only on n */
    mov rax, r14
    shl rax, 3
    mov [rsp+24], rax          /* n8 = n*8 */

    mov rax, r14
    sub rax, 2
    mov [rsp+8], rax           /* n_minus_2 = n-2 */

    mov rax, [rsp+8]
    lea rax, [rax*8]
    mov [rsp+56], rax          /* total_byte_offset = (n-2)*8 */

    mov rax, [rsp+56]
    and rax, -32
    mov [rsp+16], rax          /* end_index = total_byte_offset & ~31 */

    mov rax, [rsp+8]
    and rax, 3
    mov [rsp+64], rax          /* tail_count = (n-2) & 3 */

    /* Initialize pass counter (we do two passes per tstep) */
    mov qword [rsp+72], 2      /* we'll reuse this slot for pass counter */

.outer_loop:
    /* Check tsteps */
    mov rax, [rsp]
    test rax, rax
    jz .end_function

    /* ----- First pass (src=r12, dst=r13) ----- */
    call .do_pass
    /* Swap src and dst */
    xchg r12, r13

    /* ----- Second pass (src=r12, dst=r13) ----- */
    call .do_pass
    /* Swap back */
    xchg r12, r13

    /* Decrement tsteps and loop */
    dec qword [rsp]
    jnz .outer_loop

.end_function:
    add rsp, 80
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

/* ================================================================
 * Subroutine for one pass: compute dst from src for all interior points.
 * Uses registers:
 *   r12 = src_base, r13 = dst_base, r14 = n, r15 = n_sq
 *   r8 = n8, r10 = end_index, [rsp+56] = total_byte_offset,
 *   [rsp+64] = tail_count, [rsp+72] = temp_save_rsi
 * Clobbers: rax, rcx, rdx, rsi, rdi, r9, r11, rbx, rbp, ymm0-ymm11
 * ================================================================ */
.do_pass:
    /* Load precomputed values */
    mov r8, [rsp+24]       /* n8 */
    mov r10, [rsp+16]      /* end_index */

    /* Initialize plane bases for i=1 */
    mov rax, r12
    mov [rsp+32], rax                  /* im1_base = src_base */
    lea rax, [r12 + r15]
    mov [rsp+40], rax                  /* i_base = src_base + n_sq */
    lea rax, [r12 + 2*r15]
    mov [rsp+48], rax                  /* ip1_base = src_base + 2*n_sq */

    /* Initialize dst_i_base for i=1 */
    lea rsi, [r13 + r15]               /* dst_i_base = dst_base + n_sq */

    /* i loop counter (count down from n-2) */
    mov rbx, [rsp+8]                   /* rbx = n-2 */

.i_loop:
    /* Load plane bases for current i */
    mov rdx, [rsp+32]                  /* im1_base */
    mov rcx, [rsp+40]                  /* i_base */
    mov rdi, [rsp+48]                  /* ip1_base */

    /* Initialize row pointers for j=1 */
    lea rdx, [rdx + r8]                /* row_im1_j = im1_base + n8 */
    lea rcx, [rcx + r8]                /* row_i_j   = i_base   + n8 */
    lea rdi, [rdi + r8]                /* row_ip1_j = ip1_base + n8 */
    lea rax, [rsi + r8]                /* dst_row_j = dst_i_base + n8 */

    /* j loop counter (count down from n-2) */
    mov rbp, [rsp+8]                   /* rbp = n-2 */

.j_loop:
    /* ---- Vectorized k loop ---- */
    xor r9, r9                         /* byte index = 0 */

.k_vec_loop:
    /* Load 7 neighbor values */
    vmovupd ymm0, [rcx + 8 + r9]       /* center */
    vmovupd ymm1, [rcx + 16 + r9]      /* k+1 */
    vmovupd ymm2, [rcx + 0 + r9]       /* k-1 */

    lea r11, [rcx + r8]
    vmovupd ymm3, [r11 + 8 + r9]       /* j+1 */
    lea r11, [rcx - r8]
    vmovupd ymm4, [r11 + 8 + r9]       /* j-1 */

    vmovupd ymm5, [rdi + 8 + r9]       /* i+1 */
    vmovupd ymm6, [rdx + 8 + r9]       /* i-1 */

    /* Compute 2*center */
    vmulpd ymm7, ymm0, ymm13           /* ymm13 = 2.0 */

    /* Sum pairs */
    vaddpd ymm8, ymm5, ymm6            /* i+1 + i-1 */
    vaddpd ymm9, ymm3, ymm4            /* j+1 + j-1 */
    vaddpd ymm10, ymm1, ymm2           /* k+1 + k-1 */

    /* Subtract 2*center */
    vsubpd ymm8, ymm8, ymm7
    vsubpd ymm9, ymm9, ymm7
    vsubpd ymm10, ymm10, ymm7

    /* Sum three directions */
    vaddpd ymm8, ymm8, ymm9
    vaddpd ymm8, ymm8, ymm10

    /* Multiply by 0.125 */
    vmulpd ymm8, ymm8, ymm12           /* ymm12 = 0.125 */

    /* Add center */
    vaddpd ymm8, ymm8, ymm0

    /* Store result */
    vmovupd [rax + 8 + r9], ymm8

    /* Next vector */
    add r9, 32
    cmp r9, r10
    jl .k_vec_loop

    /* ---- Tail loop (scalar) ---- */
    mov r11, [rsp+64]                  /* tail_count */
    test r11, r11
    jz .k_done

    /* Save rsi (dst_i_base) because we need it as a temporary */
    mov [rsp+72], rsi

.k_tail_loop:
    /* Load scalar doubles */
    vmovsd xmm0, [rcx + 8 + r9]        /* center */
    vmovsd xmm1, [rcx + 16 + r9]       /* k+1 */
    vmovsd xmm2, [rcx + 0 + r9]        /* k-1 */

    lea rsi, [rcx + r8]
    vmovsd xmm3, [rsi + 8 + r9]        /* j+1 */
    lea rsi, [rcx - r8]
    vmovsd xmm4, [rsi + 8 + r9]        /* j-1 */

    vmovsd xmm5, [rdi + 8 + r9]        /* i+1 */
    vmovsd xmm6, [rdx + 8 + r9]        /* i-1 */

    /* Compute using scalar operations */
    mulsd xmm7, xmm0, xmm13            /* 2*center (xmm13 low 64 bits = 2.0) */

    addsd xmm8, xmm5, xmm6             /* i+1 + i-1 */
    addsd xmm9, xmm3, xmm4             /* j+1 + j-1 */
    addsd xmm10, xmm1, xmm2            /* k+1 + k-1 */

    subsd xmm8, xmm8, xmm7
    subsd xmm9, xmm9, xmm7
    subsd xmm10, xmm10, xmm7

    addsd xmm8, xmm8, xmm9
    addsd xmm8, xmm8, xmm10

    mulsd xmm8, xmm8, xmm12            /* *0.125 (xmm12 low 64 bits = 0.125) */
    addsd xmm8, xmm8, xmm0

    vmovsd [rax + 8 + r9], xmm8

    add r9, 8
    dec r11
    jnz .k_tail_loop

    /* Restore rsi */
    mov rsi, [rsp+72]

.k_done:
    /* Update row pointers for next j */
    add rdx, r8
    add rcx, r8
    add rdi, r8
    add rax, r8

    dec rbp
    jnz .j_loop

    /* Update plane bases and dst_i_base for next i */
    mov rdx, [rsp+32]
    add rdx, r15
    mov [rsp+32], rdx

    mov rcx, [rsp+40]
    add rcx, r15
    mov [rsp+40], rcx

    mov rdi, [rsp+48]
    add rdi, r15
    mov [rsp+48], rdi

    add rsi, r15

    dec rbx
    jnz .i_loop

    ret
