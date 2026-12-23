.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    mov     r10, [rsp+8]          /* r10 = r */

    /* Save callee-saved registers */
    push    rbx
    push    r12

    /* Registers:
       RDI = m (constant)
       RSI = n (constant)
       RDX = A (constant)
       RCX = s (constant)
       R8  = q (constant)
       R9  = p (constant)
       R10 = r (constant)
       RBX = i (row index)
       R12 = A_row pointer
       RAX = byte offset / temporary
       R11 = loop counter (vector iterations, scalar remainder)
       YMM0 = dot product accumulator (vector)
       XMM7 = dot product accumulator (scalar)
       YMM1 = broadcast r[i]
    */

    /* Initialize s to zero */
    vxorpd  ymm0, ymm0, ymm0
    mov     rbx, rdi              /* rbx = m */
    shr     rbx, 2                /* rbx = m/4 (vector chunks) */
    xor     rax, rax              /* byte offset = 0 */
    test    rbx, rbx
    jz      .zero_scalar
.zero_vec:
    vmovupd [rcx + rax], ymm0
    add     rax, 32
    dec     rbx
    jnz     .zero_vec
.zero_scalar:
    mov     r11, rdi
    and     r11, 3                /* r11 = m % 4 */
    test    r11, r11
    jz      .init_done
    vxorpd  xmm0, xmm0, xmm0
.zero_scalar_loop:
    vmovsd  [rcx + rax], xmm0
    add     rax, 8
    dec     r11
    jnz     .zero_scalar_loop

.init_done:
    xor     rbx, rbx              /* i = 0 */

.outer_loop:
    cmp     rbx, rsi
    jge     .outer_done

    /* Compute A_row = A + i * m * 8 */
    mov     rax, rbx
    imul    rax, rdi              /* rax = i * m */
    lea     r12, [rdx + rax*8]    /* r12 = A_row */

    /* Load r[i] and broadcast to YMM1 */
    vmovsd  xmm1, [r10 + rbx*8]
    vbroadcastsd ymm1, xmm1

    /* Initialize accumulators */
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  xmm7, xmm7, xmm7

    /* Vector loop over columns (4 doubles per iteration) */
    xor     rax, rax              /* byte offset = 0 */
    mov     r11, rdi
    shr     r11, 2                /* r11 = m/4 */
    test    r11, r11
    jz      .inner_scalar

.inner_vec_loop:
    vmovupd ymm2, [r12 + rax]     /* A_row[j:j+3] */
    vmovupd ymm3, [r9  + rax]     /* p[j:j+3] */
    vmovupd ymm5, [rcx + rax]     /* s[j:j+3] */

    /* q[i] += A * p */
    vmulpd  ymm4, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm4

    /* s += A * r[i] */
    vmulpd  ymm6, ymm2, ymm1
    vaddpd  ymm5, ymm5, ymm6
    vmovupd [rcx + rax], ymm5

    add     rax, 32
    dec     r11
    jnz     .inner_vec_loop

.inner_scalar:
    mov     r11, rdi
    and     r11, 3                /* r11 = m % 4 */
    test    r11, r11
    jz      .horizontal_sum

.scalar_loop:
    vmovsd  xmm2, [r12 + rax]     /* A */
    vmovsd  xmm3, [r9  + rax]     /* p */
    vmovsd  xmm5, [rcx + rax]     /* s */

    /* q[i] += A * p */
    vmulsd  xmm4, xmm2, xmm3
    vaddsd  xmm7, xmm7, xmm4

    /* s += A * r[i] */
    vmulsd  xmm6, xmm2, xmm1      /* xmm1 holds r[i] in low 64 bits */
    vaddsd  xmm5, xmm5, xmm6
    vmovsd  [rcx + rax], xmm5

    add     rax, 8
    dec     r11
    jnz     .scalar_loop

.horizontal_sum:
    /* Add scalar accumulator to first lane of vector accumulator */
    vaddsd  xmm0, xmm0, xmm7

    /* Horizontal sum of ymm0 -> xmm0 */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0

    /* Store q[i] */
    vmovsd  [r8 + rbx*8], xmm0

    inc     rbx
    jmp     .outer_loop

.outer_done:
    pop     r12
    pop     rbx
    ret

.size bicg, .-bicg
