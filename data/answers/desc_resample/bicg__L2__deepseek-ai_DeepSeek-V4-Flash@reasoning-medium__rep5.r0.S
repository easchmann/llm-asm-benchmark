/* bicg: computes s = A^T r and q = A p
   A is n x m row-major, s and p length m, q and r length n.
   Uses AVX2 (if available), no AVX-512.
   System V AMD64, AT&T syntax.
*/

    .text
    .globl bicg
bicg:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into persistent registers */
    movq    %rdi, %r12      /* m */
    movq    %rsi, %r13      /* n */
    movq    %rdx, %rbx      /* A (row pointer) */
    movq    %rcx, %r14      /* s */
    movq    %r8,  %r11      /* q */
    movq    48(%rsp), %r10  /* r (after 5 pushes, original 7th arg at 48(%rsp)) */
    /* %r9 = p remains in place */

    /* Compute row stride (m*8) in %rdx */
    movq    %r12, %rdx
    shlq    $3, %rdx

    /* ------------------ Zero the output vector s ------------------ */
    xorl    %eax, %eax              /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    $4, %r12
    jl      .Lzero_scalar

.Lzero_vec:
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    leaq    -3(%r12), %rcx
    cmpq    %rcx, %rax
    jl      .Lzero_vec

.Lzero_scalar:
    cmpq    %r12, %rax
    jge     .Lzero_done
.Lzero_scalar_loop:
    movq    $0, (%r14,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lzero_scalar_loop
.Lzero_done:

    /* ------------------ Main loop over rows ------------------ */
    /* r10 = r pointer, r11 = q pointer, rbx = current row start */
.Lrow_loop:
    testq   %r13, %r13
    jle     .Ldone

    /* Save row start */
    movq    %rbx, %r15

    /* Load r[i] broadcast to ymm1 */
    vbroadcastsd (%r10), %ymm1

    /* Zero accumulators for q */
    vxorpd  %ymm2, %ymm2, %ymm2    /* vector part */
    vxorpd  %xmm6, %xmm6, %xmm6    /* scalar part (tail) */

    /* Set pointers for column loop */
    movq    %r9, %r8               /* p_ptr = p */
    movq    %r14, %rcx             /* s_ptr = s */
    leaq    (%rbx,%rdx), %rdi      /* row_end = row_start + m*8 */

    /* Compute vector end = row_start + floor(m/4)*4*8 */
    movq    %r12, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %rsi

    /* Vectorized column loop (process 4 columns at a time) */
.Lvec_loop:
    cmpq    %rsi, %rbx
    jae     .Lvec_loop_end

    vmovupd (%rbx), %ymm3          /* A[i][j..j+3] */
    vmovupd (%r8),  %ymm4          /* p[j..j+3] */
    vfmadd231pd %ymm3, %ymm4, %ymm2   /* q_acc += A * p */

    vmovupd (%rcx), %ymm5          /* s[j..j+3] */
    vfmadd231pd %ymm3, %ymm1, %ymm5   /* s += A * r[i] */
    vmovupd %ymm5, (%rcx)

    addq    $32, %rbx
    addq    $32, %r8
    addq    $32, %rcx
    jmp     .Lvec_loop
.Lvec_loop_end:

    /* Scalar tail for remaining columns */
.Ltail_loop:
    cmpq    %rdi, %rbx
    jae     .Ltail_loop_end

    movsd   (%rbx), %xmm3          /* a */
    movsd   (%r8),  %xmm4          /* p[j] */
    vfmadd231sd %xmm3, %xmm4, %xmm6   /* q_tail += a * p[j] */

    movsd   (%rcx), %xmm5          /* s[j] */
    vfmadd231sd %xmm3, %xmm1, %xmm5   /* s[j] += a * r[i] */
    movsd   %xmm5, (%rcx)

    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %rcx
    jmp     .Ltail_loop
.Ltail_loop_end:

    /* Combine vector and scalar parts of q accumulator */
    vextractf128 $1, %ymm2, %xmm7   /* high two doubles */
    vaddpd  %xmm2, %xmm7, %xmm7     /* sum low and high pairs */
    vhaddpd %xmm7, %xmm7, %xmm7     /* horizontal add */
    vaddsd  %xmm7, %xmm6, %xmm6     /* add scalar tail */
    vmovsd  %xmm6, (%r11)           /* store q[i] */

    /* Advance row pointers and decrement row count */
    addq    $8, %r10                /* r++ */
    addq    $8, %r11                /* q++ */
    leaq    (%r15,%rdx), %rbx       /* next row start */
    decq    %r13
    jnz     .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
