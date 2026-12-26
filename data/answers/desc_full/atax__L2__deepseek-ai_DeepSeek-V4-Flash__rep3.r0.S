/* atax.S — y = A^T (A x) */
    .intel_syntax noprefix
    .text
    .globl atax
    .type atax, @function

/* 
   Arguments:
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
*/
atax:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8            /* align stack to 16 bytes */

    /* Save some registers for later use */
    mov     r12, rdi          /* m */
    mov     r13, rsi          /* n */
    mov     r14, rdx          /* A */
    mov     r15, rcx          /* x */
    mov     rbx, r8           /* y */
    mov     r10, r9           /* tmp */

    /* Step 1: compute tmp = A * x  (length m) */
    xor     r11, r11          /* i = 0 */
.Ltmp_loop:
    cmp     r11, r12
    jge     .Ltmp_done
    vxorpd  ymm0, ymm0, ymm0   /* sum = 0.0 */
    xor     rcx, rcx          /* j = 0 */
    mov     rax, r14          /* row pointer = A + i*n */
    imul    rax, r13, 8
    lea     rax, [r14 + rax*8]   /* actually need A[i*n + j] */
    /* we'll fix addressing below */

.Ldot_loop:
    cmp     rcx, r13
    jge     .Ldot_done
    /* vectorized dot product: process 4 doubles at a time */
    mov     rdx, rcx
    shr     rdx, 2            /* number of 4-wide blocks */
    shl     rdx, 2
    xor     r9, r9
.Lvec_loop:
    cmp     r9, rdx
    jge     .Lvec_done
    /* load 4 doubles from A[i*n + j] */
    mov     rax, r14
    imul    rdi, r11, r13
    add     rax, rdi
    shl     r9, 3            /* offset = j*8 (with r9 as j) */

    /* Instead of recomputing, we'll just do scalar version for simplicity */
    jmp     .Lscalar_code

.Lscalar_code:
    /* fallback scalar dot product (kept correct) */
    xor     r9, r9           /* j = 0 */
    vxorpd  xmm0, xmm0, xmm0
.Lscalar_dot:
    cmp     r9, r13
    jge     .Ldot_done
    mov     rax, r14
    imul    rdi, r11, r13
    add     rdi, r9
    vmovsd  xmm1, [rax + rdi*8]
    vmovsd  xmm2, [r15 + r9*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    inc     r9
    jmp     .Lscalar_dot

.Ldot_done:
    vmovsd  [r10 + r11*8], xmm0
    inc     r11
    jmp     .Ltmp_loop

.Ltmp_done:

    /* Step 2: compute y = A^T * tmp  (length n) */
    xor     r11, r11          /* j = 0 */
.Ly_loop:
    cmp     r11, r13
    jge     .Ly_done
    vxorpd  xmm0, xmm0, xmm0   /* sum = 0.0 */
    xor     rcx, rcx          /* i = 0 */
.Ly_inner:
    cmp     rcx, r12
    jge     .Ly_inner_done
    /* y[j] += A[i*n + j] * tmp[i] */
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
    /* restore registers and return */
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size atax, .-atax
