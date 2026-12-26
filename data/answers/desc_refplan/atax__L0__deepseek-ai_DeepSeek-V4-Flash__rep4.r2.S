    .text
    .globl atax
    .type atax, @function
atax:
    /* Registers:
       rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp (as passed)
       We'll keep:
         rdi = row counter (m)
         rsi = n (unchanged)
         rdx = pointer to current row of A
         rbx = pointer to x (need to save because rcx is caller-saved but we need it)
         r8 = y (base)
         r9 = pointer to current tmp[i]
         r10 = loop index j
         r11 = n & ~3 (vector count)
         rax = temporary for counts/offsets
    */

    push   %rbx              /* save callee-saved register we use */
    mov    %rcx, %rbx        /* rbx = x pointer */

    /* ---- Clear y vector part ---- */
    xor    %eax, %eax
    mov    %rsi, %r11
    and    $-4, %r11         /* r11 = n & ~3 */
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
    mov    %rdi, %rdi        /* rdi = m (row count) */
    mov    %rdx, %rdx        /* rdx = A base (start of row 0) */
    mov    %r9, %r9          /* r9 = tmp pointer (start) */

.Lrow_loop:
    test   %rdi, %rdi
    jle    .Ldone

    /* ---- Dot product tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd %ymm0, %ymm0, %ymm0   /* accumulate in ymm0 */
    xor    %ecx, %ecx            /* j = 0 */
    mov    %r11, %r10            /* vector limit */
    test   %r10, %r10
    je     .Ldot_scalar
.Ldot_vector:
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add    $4, %rcx
    cmp    %r10, %rcx
    jl     .Ldot_vector
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    jmp    .Ldot_scalar

.Ldot_scalar:
    cmp    %rsi, %rcx
    jge    .Lstore_tmp
.Ldot_scalar_loop:
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd (%rbx,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    cmp    %rsi, %rcx
    jl     .Ldot_scalar_loop

.Lstore_tmp:
    vmovsd %xmm0, (%r9)     /* tmp[i] = dot product */

    /* ---- Update y[j] += A[i][j] * tmp[i] ---- */
    vbroadcastsd (%r9), %ymm0   /* broadcast tmp[i] to all lanes */
    xor    %ecx, %ecx
    mov    %r11, %r10           /* vector limit */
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
    shl    $3, %rax          /* n*8 */
    add    %rax, %rdx
    add    $8, %r9
    dec    %rdi
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    pop    %rbx
    ret
    .size atax, .-atax
