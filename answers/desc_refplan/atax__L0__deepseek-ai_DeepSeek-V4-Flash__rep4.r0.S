    .text
    .globl atax
    .type atax, @function
atax:
    /* Clear y */
    xor    %eax, %eax
    mov    %rsi, %r11
    and    $-4, %r11          /* r11 = n & ~3 */
    test   %r11, %r11
    je     .Lclear_y_scalar
    vxorpd %ymm0, %ymm0, %ymm0
.Lclear_y_vector:
    vmovupd %ymm0, (%r8,%rax,8)
    add    $4, %rax
    cmp    %r11, %rax
    jl     .Lclear_y_vector
.Lclear_y_scalar:
    cmp    %rsi, %rax
    jge    .Lrow_loop_init
.Lclear_y_scalar_loop:
    vmovsd %xmm0, (%r8,%rax,8)
    inc    %rax
    cmp    %rsi, %rax
    jl     .Lclear_y_scalar_loop

.Lrow_loop_init:
    mov    %rdi, %rdi         /* rdi = m (row count) */
    mov    %rdx, %rdx         /* rdx = A base */
    xor    %r9, %r9           /* offset for tmp, not needed as we use r9 as pointer */
    mov    %rdx, %r9          /* r9 = &tmp[0]? No, r9 = pointer to tmp */
    mov    %r9, %r9
    /* Actually we set r9 = tmp pointer */
    mov    %r8, %r8
    /* Set up r9 = tmp */
    mov    %r9, %r9
    /* r9 already has tmp from arguments, but we need to store per row */
    /* We'll use r9 as current tmp pointer, and advance by 8 each row */
    mov    %rdi, %rdi
    /* rdi = m */
    mov    %rsi, %r10
    mov    %r10, %r10
    /* r10 = n (used for scalar loops) */
    xor    %eax, %eax         /* row index counter */

.Lrow_loop:
    /* check if row loop done */
    test   %rdi, %rdi
    jle    .Ldone

    /* dot product */
    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = 0.0 */
    xor    %ecx, %ecx            /* j = 0 */
    mov    %r11, %r10
    test   %r10, %r10
    je     .Ldot_scalar
.Ldot_vector:
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rcx,%rcx? no, x base is rcx, but we clobbered rcx with j) 
    /* fix: we need x in a separate register, say r11? plan says use rcx for j, but x is in rcx initially. We'll store x temporarily in r11? Careful. */
    /* Actually we can use r11 for x pointer since r11 holds tmp. r11 = n rounded down */
    /* Let's correct: keep x in r11, n in rsi, but r11 is used as loop bound; can't do both. */
    /* We'll use r11 as x pointer, rsi as n, but then r11 is not loop bound anymore. */
    /* Let's adjust: use r8 for y, r9 for tmp, rdx for A, rcx for x, rdi for m, rsi for n, r10 for j, r11 for loop bound temporarily. */
    /* We'll recompute on the fly. For simplicity, we use r11 = n rounded down, r10 = j, rcx = x pointer. */
    /* At entry, rcx = x, but we'll move to r11, and use rcx as j. */
    mov    %rcx, %r11          /* save x pointer */
    xor    %ecx, %ecx          /* j = 0 */
    mov    %rsi, %r10
    and    $-4, %r10           /* r10 = n & ~3 */
    test   %r10, %r10
    je     .Ldot_scalar
.Ldot_vector_loop:
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add    $4, %rcx
    cmp    %r10, %rcx
    jl     .Ldot_vector_loop
    /* reduce ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    /* now xmm0[0] = dot product scalar */
.Ldot_scalar:
    cmp    %rsi, %rcx
    jge    .Lstore_tmp
.Ldot_scalar_loop:
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd (%r11,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    cmp    %rsi, %rcx
    jl     .Ldot_scalar_loop

.Lstore_tmp:
    vmovsd %xmm0, (%r9)    /* tmp[i] = dot product */

    /* Update y */
    vbroadcastsd (%r9), %ymm0   /* broadcast tmp[i] */
    xor    %ecx, %ecx
    mov    %rsi, %r10
    and    $-4, %r10
    test   %r10, %r10
    je     .Lupdate_y_scalar
.Lupdate_y_vector:
    vmovupd (%rdx,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rcx,8)
    add    $4, %rcx
    cmp    %r10, %rcx
    jl     .Lupdate_y_vector
.Lupdate_y_scalar:
    cmp    %rsi, %rcx
    jge    .Lnext_row
.Lupdate_y_scalar_loop:
    vmovsd (%rdx,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%rcx,8)
    inc    %rcx
    cmp    %rsi, %rcx
    jl     .Lupdate_y_scalar_loop

.Lnext_row:
    /* advance A by n*8, tmp by 8 */
    mov    %rsi, %rax
    shl    $3, %rax         /* n*8 */
    add    %rax, %rdx
    add    $8, %r9
    dec    %rdi
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
