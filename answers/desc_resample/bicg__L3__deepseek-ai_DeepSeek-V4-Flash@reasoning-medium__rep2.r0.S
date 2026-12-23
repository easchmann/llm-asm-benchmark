/* bicg implementation in x86-64 AT&T assembly */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Save arguments to callee‑saved registers */
    mov %rdi, %r12      /* m */
    mov %rsi, %r13      /* n */
    mov %rdx, %r14      /* A */
    mov %rcx, %rbx      /* s */
    mov %r8,  %r15      /* q */
    mov %r9,  %r10      /* p */
    mov 16(%rbp), %r11  /* r (7th argument) */

    /* ------------------------------------------------ */
    /* Zero the output array s[0..m-1]                  */
    /* ------------------------------------------------ */
    vxorps %ymm0, %ymm0, %ymm0
    mov %rbx, %rax          /* pointer to s */
    mov %r12, %rcx
    shr $2, %rcx            /* m/4 (vector loop count) */
    test %rcx, %rcx
    jz  .Lzero_s_tail
.Lzero_s_vec:
    vmovupd %ymm0, (%rax)
    add $32, %rax
    dec %rcx
    jnz .Lzero_s_vec
.Lzero_s_tail:
    mov %r12, %rcx
    and $3, %rcx            /* m % 4 */
    test %rcx, %rcx
    jz  .Lzero_s_done
.Lzero_s_tail_loop:
    movq $0, (%rax)
    add $8, %rax
    dec %rcx
    jnz .Lzero_s_tail_loop
.Lzero_s_done:

    /* ------------------------------------------------ */
    /* Compute s = A^T * r                              */
    /* ------------------------------------------------ */
    xor %eax, %eax          /* i = 0 */
.Ls_row_loop:
    mov %r13, %rdi
    cmp %rax, %rdi          /* compare n with i */
    jle .Ls_row_loop_end    /* if i >= n, exit */

    /* r_i */
    vmovsd (%r11), %xmm0
    vbroadcastsd %xmm0, %ymm1   /* ymm1 = {r_i, r_i, r_i, r_i} */

    /* A_row = A + i*m */
    mov %rax, %rdx
    imul %r12, %rdx
    add %r14, %rdx

    /* s_ptr = base(s) */
    mov %rbx, %rsi

    /* vector part (m/4 iterations) */
    mov %r12, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz  .Ls_row_tail
.Ls_row_vec:
    vmovupd (%rdx), %ymm2    /* A[0..3] */
    vmovupd (%rsi), %ymm3    /* s[0..3] */
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add $32, %rdx
    add $32, %rsi
    dec %rcx
    jnz .Ls_row_vec

.Ls_row_tail:
    /* scalar tail */
    mov %r12, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz  .Ls_row_next
.Ls_row_tail_loop:
    vmovsd (%rdx), %xmm2
    vmovsd (%rsi), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add $8, %rdx
    add $8, %rsi
    dec %rcx
    jnz .Ls_row_tail_loop

.Ls_row_next:
    inc %rax
    add $8, %r11        /* advance r pointer */
    jmp .Ls_row_loop
.Ls_row_loop_end:

    /* ------------------------------------------------ */
    /* Compute q = A * p                                */
    /* ------------------------------------------------ */
    mov %r15, %rsi          /* q_ptr = q base */
    xor %eax, %eax          /* i = 0 */
.Lq_row_loop:
    mov %r13, %rdi
    cmp %rax, %rdi
    jle .Lq_done

    /* A_row = A + i*m */
    mov %rax, %rdx
    imul %r12, %rdx
    add %r14, %rdx

    /* p_ptr = p base */
    mov %r10, %rcx

    /* zero accumulation vector */
    vxorps %ymm2, %ymm2, %ymm2

    /* vector part */
    mov %r12, %r8
    shr $2, %r8
    test %r8, %r8
    jz  .Lq_tail
.Lq_vec_loop:
    vmovupd (%rdx), %ymm3   /* A[i][j..j+3] */
    vmovupd (%rcx), %ymm4   /* p[j..j+3]   */
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $32, %rdx
    add $32, %rcx
    dec %r8
    jnz .Lq_vec_loop

    /* reduce 4 partial sums in ymm2 to one in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lq_tail:
    /* scalar tail */
    mov %r12, %r8
    and $3, %r8
    test %r8, %r8
    jz  .Lq_store
.Lq_tail_loop:
    vmovsd (%rdx), %xmm3
    vmovsd (%rcx), %xmm4
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add $8, %rdx
    add $8, %rcx
    dec %r8
    jnz .Lq_tail_loop

.Lq_store:
    vmovsd %xmm2, (%rsi)
    add $8, %rsi
    inc %rax
    jmp .Lq_row_loop
.Lq_done:

    /* restore registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size bicg, .-bicg
