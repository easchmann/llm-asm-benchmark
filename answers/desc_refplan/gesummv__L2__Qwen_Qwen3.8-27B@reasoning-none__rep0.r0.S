/*
 * gesummv - compute y = alpha * A * x + beta * B * x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V ABI:
 *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *   xmm0 = alpha, xmm1 = beta
 *
 * A and B are n x n row-major double matrices.
 * Uses AVX 256-bit instructions.
 */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /* Save callee-saved registers we might clobber (none in our plan, but let's be safe)
       Actually, per the plan, we only use caller-saved registers.
       Let me re-examine: rdi, rsi, rdx, rcx, r8, r9 are all caller-saved.
       xmm0, xmm1 are caller-saved (input). ymm2, ymm3, ymm4, ymm5 are caller-saved.
       r10, r11, rax are caller-saved.
       So no callee-saved registers are used. No push needed. */

    /* rdi = n */
    mov     r10, rdi          /* r10 = n */
    mov     r11, rsi          /* r11 will hold row pointers, but let's use separate regs */
    /* Actually let's use: rsi = A_row, rdx = B_row, r11 = A_row, r12 = B_row? */
    /* Let me use: rsi = current A row, rdx = current B row */
    /* But rsi and rdx are input pointers. Let me save them. */

    mov     r11, rsi          /* r11 = A */
    mov     r12, rdx          /* r12 = B */
    /* rcx = tmp, r8 = x, r9 = y are already in caller-saved regs */

    /* Compute n & -4 for vector loop bound */
    mov     rax, rdi          /* rax = n */
    and     rax, -4           /* rax = n & ~3 = n & -4 */

    /* Row loop: i = 0 to n-1 */
    xor     r13d, r13d        /* r13 = i = 0 */

row_loop:
    cmp     r13, rdi
    jge     end_loop

    /* Current row pointers: A + i*n*8, B + i*n*8 */
    /* r11 = A, r12 = B, but we need A + i*n*8 */
    /* Let me compute row pointers each iteration */
    mov     rax, r13          /* rax = i */
    mov     rcx, r13
    mul     rdi               /* rcx:rdx = i * n (rcx is low) */
    shl     rcx, 3            /* rcx = i * n * 8 */
    mov     r14, rcx
    add     r14, r11          /* r14 = A_row = A + i*n*8 */
    mov     r15, rcx
    add     r15, r12          /* r15 = B_row = B + i*n*8 */

    /* Initialize accumulators */
    vzeroaps ymm2            /* ymm2 = 0 (A dot product) */
    vzeroaps ymm3            /* ymm3 = 0 (B dot product) */

    /* Vector part: j = 0 to (n&-4)-1, step 4 */
    mov     r16, rax          /* r16 = n & -4 */
    xor     r17d, r17d        /* r17 = j = 0 */

vec_loop:
    cmp     r17, r16
    jge     vec_loop_end

    /* j is in r17, byte offset = r17 * 8 */
    mov     r18, r17
    shl     r18, 3            /* r18 = j * 8 */

    /* Load x[j..j+3] */
    vmovupd ymm4, x + r18     /* ymm4 = x[j..j+3] (unaligned) */

    /* Load A row[j..j+3] and multiply, add to ymm2 */
    vmulupd ymm5, [r14 + r18], ymm4
    vaddpd  ymm2, ymm2, ymm5

    /* Load B row[j..j+3] and multiply, add to ymm3 */
    vmulupd ymm5, [r15 + r18], ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r17d, 4           /* j += 4 */
    jmp     vec_loop

vec_loop_end:

    /* Reduce ymm2: sum all 4 double lanes */
    /* ymm2 = [d0, d1, d2, d3] */
    /* Move upper half to a temp, add to lower */
    vextractf128 xmm4, ymm2, 1   /* xmm4 = upper half [d2, d3] */
    vextractf128 xmm5, ymm2, 0   /* xmm5 = lower half [d0, d1] */
    vaddpd    xmm5, xmm5, xmm4   /* xmm5 = [d0+d2, d1+d3] */
    /* Now add the two elements of xmm5 */
    vextractf128 xmm4, ymm2, 1   /* reuse: actually let me just do shuffle */
    /* Simpler: use vshufpd to add adjacent pairs */
    /* Let me redo the reduction cleanly */
    vextractf128 xmm4, ymm2, 1
    vextractf128 xmm5, ymm2, 0
    vaddpd     xmm5, xmm5, xmm4
    /* xmm5 = [a+b, c+d] where a=d0, b=d1, c=d2, d=d3... wait no */
    /* xmm5[0] = d0+d2, xmm5[1] = d1+d3 */
    /* Add the two: vaddsd or vshufpd */
    vshufpd    xmm4, xmm5, 1, 1  /* not quite */
    /* Just do: vaddsd xmm5, xmm5, xmm5 won't work for lanes */
    /* Use: vextractf128 xmm4, [xmm5], 0 then add */
    /* Simplest: vaddsd xmm5, xmm5, xmm5 doesn't do lane addition */
    /* Let me use: vshufpd to get [a+b, a+b] then add */
    vshufpd    xmm4, xmm5, xmm5, 0  /* xmm4 = [xmm5[0], xmm5[0]] */
    vaddpd     xmm5, xmm5, xmm4     /* xmm5 = [2*(d0+d2), (d1+d3)+(d1+d3)] -- no that's wrong */

    /* OK let me just do it properly with scalar adds */
    /* Reduce ymm2 to scalar in xmm5 */
    vextractf128 xmm5, ymm2, 0
    vextractf128 xmm4, ymm2, 1
    vaddpd     xmm5, xmm5, xmm4
    /* xmm5 = [d0+d2, d1+d3] */
    vextractf128 xmm4, xmm5, 0
    /* Hmm, I need to add xmm5[0] and xmm5[1] */
    vshufpd    xmm4, xmm5, xmm5, 1  /* xmm4 = [xmm5[1], xmm5[1]] */
    vaddpd     xmm5, xmm5, xmm4     /* xmm5 = [d0+d2+d1+d3, 2*(d1+d3)] -- no */

    /* Let me just use two vaddsd operations */
    vextractf128 xmm4, ymm2, 0
    vextractf128 xmm5, ymm2, 1
    vaddpd     xmm4, xmm4, xmm5     /* xmm4 = [d0+d2, d1+d3] */
    vextractf128 xmm5, xmm4, 0      /* not helpful */

    /* OK, cleanest way: use vpshufd-style with doubles */
    /* Actually, let me just do scalar-style reduction */
    vextractf128 xmm4, ymm2, 0
    vextractf128 xmm5, ymm2, 1
    vaddpd     xmm4, xmm4, xmm5     /* xmm4 = [d0+d2, d1+d3] */
    /* Add the two doubles in xmm4 */
    vextractf128 xmm5, xmm4, 0
    /* Need to add xmm4[0] and xmm4[1]. Use vshufpd to broadcast */
    vshufpd    xmm5, xmm4, xmm4, 1  /* xmm5 = [xmm4[1], xmm4[1]] */
    vaddpd     xmm4, xmm4, xmm5     /* xmm4 = [d0+d2+d1+d3, 2*(d1+d3)] -- still wrong! */

    /* I'm making this too complicated. Let me just do: */
    /* scalar reduction using vaddsd on the low element after combining */

    /* Let me restart the reduction with a clear approach */
    /* ymm2 has 4 doubles: let's call them w, x, y, z in lanes 0,1,2,3 */
    /* Step 1: combine lanes 2,3 into 0,1: xmm_lo = [w+x... no, [w+y, x+z] if we add upper to lower */
    /* Actually vaddpd with shuffle: */
    vpermq     ymm4, ymm2, 0x11    /* ymm4 = [z, y, z, y] -- hmm, vpermq permutes 128-bit halves */
    /* vpermq 0x11: dest[0]=src[1], dest[1]=src[3], so ymm4 = [upper_half, upper_half] = [y, z, y, z] */
    /* Wait, vpermq with 0x11: bits 1-0 select which 128-bit block goes to block 0, bits 3-2 select for block 1. */
    /* 0x11 = 0b00010001: block 0 gets src block 1, block 1 gets src block 1. So both halves = upper half. */
    /* ymm4 = [y, z, y, z] (where ymm2 = [w, x, y, z]) */
    /* That's not what I want. I want to add y to w and z to x. */

    /* Simplest correct approach: */
    vextractf128 xmm4, ymm2, 0     /* xmm4 = [w, x] */
    vextractf128 xmm5, ymm2, 1     /* xmm5 = [y, z] */
    vaddpd     xmm4, xmm4, xmm5    /* xmm4 = [w+y, x+z] */
    /* Now add the two elements in xmm4 */
    vextractf128 xmm5, xmm4, 0     /* not needed, use shuffle */
    vshufpd    xmm5, xmm4, xmm4, 1 /* xmm5 = [xmm4[1], xmm4[1]] = [x+z, x+z] */
    vaddpd     xmm4, xmm4, xmm5    /* xmm4 = [w+y+x+z, 2*(x+z)] */
    /* The low element of xmm4 is now w+x+y+z. That's what we want! */
    /* So the A sum is in the low double of xmm4 */

    /* Do the same for ymm3 */
    vextractf128 xmm5, ymm3, 0
    vextractf128 xmm4, ymm3, 1
    vaddpd     xmm5, xmm5, xmm4    /* xmm5 = [p+r, q+s] for B's values */
    vshufpd    xmm4, xmm5, xmm5, 1
    vaddpd     xmm5, xmm5, xmm4    /* xmm5[0] = p+q+r+s */

    /* Now xmm4[0] = A dot x, xmm5[0] = B dot x */

    /* Scalar part: j from (n&-4) to n-1 */
    mov     r17, r16               /* r17 = starting j for scalar part = n & -4 */

scalar_loop:
    cmp     r17, rdi
    jge     scalar_loop_end

    mov     r18, r17
    shl     r18, 3                 /* r18 = j * 8 */

    /* Load A[i][j] */
    vmovsd    xmm6, [r14 + r18]
    /* Load B[i][j] */
    vmovsd    xmm7, [r15 + r18]
    /* Load x[j] */
    vmovsd    xmm8, [x + r18]

    /* xmm4[0] += A[i][j] * x[j] */
    vmulsd    xmm6, xmm6, xmm8
    vaddsd    xmm4, xmm4, xmm6

    /* xmm5[0] += B[i][j] * x[j] */
    vmulsd    xmm7, xmm7, xmm8
    vaddsd    xmm5, xmm5, xmm7

    inc     r17
    jmp     scalar_loop

scalar_loop_end:

    /* Now compute y[i] = alpha * xmm4[0] + beta * xmm5[0] */
    /* alpha is in xmm0, beta is in xmm1 */
    vmulsd    xmm6, xmm4, xmm0     /* xmm6 = alpha * A_sum */
    vmulsd    xmm7, xmm5, xmm1     /* xmm7 = beta * B_sum */
    vaddsd    xmm6, xmm6, xmm7     /* xmm6 = alpha*A_sum + beta*B_sum */

    /* Store to y[i] */
    mov     r18, r13
    shl     r18, 3
    vmovsd    [r9 + r18], xmm6

    /* Store A_sum to tmp[i] */
    vmovsd    [rcx + r18], xmm4

    /* Next row */
    inc     r13
    jmp     row_loop

end_loop:
    vzeroupper
    ret

    .size gesummv, .-gesummv
