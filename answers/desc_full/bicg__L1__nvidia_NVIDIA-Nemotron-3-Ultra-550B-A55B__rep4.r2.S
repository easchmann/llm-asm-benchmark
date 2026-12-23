.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    mov     8(%rsp), %r10           /* r10 = r */

    /* Save callee-saved registers */
    push    %rbx
    push    %r12

    /* Registers:
       RDI = m (columns, constant)
       RSI = n (rows, constant)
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
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rdi, %rbx              /* rbx = m */
    shr     $2, %rbx                /* rbx = m/4 (vector chunks) */
    xor     %rax, %rax              /* byte offset = 0 */
    test    %rbx, %rbx
    jz      .zero_scalar
.zero_vec:
    vmovupd %ymm0, (%rcx, %rax)
    add     $32, %rax
    dec     %rbx
    jnz     .zero_vec
.zero_scalar:
    mov     %rdi, %r11
    and     $3, %r11                /* r11 = m % 4 */
    test    %r11, %r11
    jz      .init_done
    vxorpd  %xmm0, %xmm0, %xmm0
.zero_scalar_loop:
    vmovsd  %xmm0, (%rcx, %rax)
    add     $8, %rax
    dec     %r11
    jnz     .zero_scalar_loop

.init_done:
    xor     %rbx, %rbx              /* i = 0 */

.outer_loop:
    cmp     %rsi, %rbx
    jge     .outer_done

    /* Compute A_row = A + i * m * 8 */
    mov     %rbx, %rax
    imul    %rdi, %rax              /* rax = i * m */
    lea     (%rdx, %rax, 8), %r12   /* r12 = A_row */

    /* Load r[i] and broadcast to YMM1 */
    vmovsd  (%r10, %rbx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Initialize accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm7, %xmm7, %xmm7

    /* Vector loop over columns (4 doubles per iteration) */
    xor     %rax, %rax              /* byte offset = 0 */
    mov     %rdi, %r11
    shr     $2, %r11                /* r11 = m/4 */
    test    %r11, %r11
    jz      .inner_scalar

.inner_vec_loop:
    vmovupd (%r12, %rax), %ymm2     /* A_row[j:j+3] */
    vmovupd (%r9, %rax), %ymm3      /* p[j:j+3] */
    vmovupd (%rcx, %rax), %ymm5     /* s[j:j+3] */

    /* q[i] += A * p */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* s += A * r[i] */
    vmulpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rax)

    add     $32, %rax
    dec     %r11
    jnz     .inner_vec_loop

.inner_scalar:
    mov     %rdi, %r11
    and     $3, %r11                /* r11 = m % 4 */
    test    %r11, %r11
    jz      .horizontal_sum

.scalar_loop:
    vmovsd  (%r12, %rax), %xmm2     /* A */
    vmovsd  (%r9, %rax), %xmm3      /* p */
    vmovsd  (%rcx, %rax), %xmm5     /* s */

    /* q[i] += A * p */
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7

    /* s += A * r[i] */
    vmulsd  %xmm2, %xmm1, %xmm6     /* xmm1 holds r[i] in low 64 bits */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx, %rax)

    add     $8, %rax
    dec     %r11
    jnz     .scalar_loop

.horizontal_sum:
    /* Add scalar accumulator to first lane of vector accumulator */
    vaddsd  %xmm7, %xmm0, %xmm0

    /* Horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = total sum */

    /* Store q[i] */
    vmovsd  %xmm0, (%r8, %rbx, 8)

    inc     %rbx
    jmp     .outer_loop

.outer_done:
    pop     %r12
    pop     %rbx
    ret

.size bicg, .-bicg
