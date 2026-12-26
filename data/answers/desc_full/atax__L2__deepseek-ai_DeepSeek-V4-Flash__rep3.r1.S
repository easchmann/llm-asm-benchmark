    .text
    .globl atax
    .type atax, @function

atax:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8

    mov     r12, rdi          /* m */
    mov     r13, rsi          /* n */
    mov     r14, rdx          /* A */
    mov     r15, rcx          /* x */
    mov     rbx, r8           /* y */
    mov     r10, r9           /* tmp */

    /* Step 1: tmp = A * x  (length m) */
    xor     r11, r11          /* i = 0 */
.Ltmp_loop:
    cmp     r11, r12
    jge     .Ltmp_done

    vxorpd  ymm0, ymm0, ymm0   /* sum = 0.0 */
    xor     rcx, rcx          /* j = 0 */
    mov     rax, r14
    imul    rdi, r11, r13
    add     rax, rdi          /* row pointer = A + i*n */

.Ldot_loop:
    cmp     rcx, r13
    jge     .Ldot_done

    /* vectorized 4 doubles at a time if possible */
    mov     r9, r13
    sub     r9, rcx
    cmp     r9, 4
    jl      .Lscalar_part       /* if less than 4 elements left, scalar */

    vmovupd ymm1, [rax + rcx*8]
    vmovupd ymm2, [r15 + rcx*8]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 4
    jmp     .Ldot_loop

.Lscalar_part:
    cmp     rcx, r13
    jge     .Ldot_done
    vmovsd  xmm1, [rax + rcx*8]
    vmovsd  xmm2, [r15 + rcx*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    inc     rcx
    jmp     .Lscalar_part

.Ldot_done:
    /* store lower double of ymm0 (sum) to tmp[i] */
    vmovsd  [r10 + r11*8], xmm0
    inc     r11
    jmp     .Ltmp_loop

.Ltmp_done:

    /* Step 2: y = A^T * tmp  (length n) */
    xor     r11, r11          /* j = 0 */
.Ly_loop:
    cmp     r11, r13
    jge     .Ly_done

    vxorpd  xmm0, xmm0, xmm0   /* sum = 0.0 */
    xor     rcx, rcx          /* i = 0 */

.Ly_inner:
    cmp     rcx, r12
    jge     .Ly_inner_done
    mov     rax, r14
    imul    rdi, rcx, r13
    add     rdi, r11
    vmovsd  xmm1, [rax + rdi*8]     /* A[i*n + j] */
    vmovsd  xmm2, [r10 + rcx*8]     /* tmp[i] */
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    inc     rcx
    jmp     .Ly_inner

.Ly_inner_done:
    vmovsd  [rbx + r11*8], xmm0
    inc     r11
    jmp     .Ly_loop

.Ly_done:
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size atax, .-atax
