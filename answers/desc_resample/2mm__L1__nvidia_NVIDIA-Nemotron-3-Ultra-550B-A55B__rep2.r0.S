.globl mm2
.type mm2, @function
mm2:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move integer arguments to callee-saved registers */
    movq    %rdi, %r14        /* ni */
    movq    %rsi, %r15        /* nj */
    movq    %rdx, %rbx        /* nk */
    movq    %rcx, %r13        /* nl */

    /* Floating-point arguments */
    vmovsd  %xmm0, %xmm2      /* alpha */
    vmovsd  %xmm1, %xmm3      /* beta */

    /* Pointer arguments */
    movq    %r8, %r12         /* tmp */
    movq    %r9, %r8          /* A */

    /* Stack arguments (B, C, D) – 6 pushes = 48 bytes offset */
    movq    56(%rsp), %r9     /* B */
    movq    64(%rsp), %r10    /* C */
    movq    72(%rsp), %rbp    /* D */

    /* Precompute strides in bytes */
    movq    %rbx, %r11
    shlq    $3, %r11          /* nk8 = nk * 8 */
    movq    %r15, %rax
    shlq    $3, %rax          /* nj8 = nj * 8 */
    movq    %r13, %rcx
    shlq    $3, %rcx          /* nl8 = nl * 8 */

    /* Save C_base to red zone (we'll overwrite %r10 in part 1) */
    movq    %r10, -8(%rsp)

    /* ------------------------------------------------------------------ */
    /* Part 1: tmp = alpha * A * B                                        */
    /* ------------------------------------------------------------------ */
    /* Zero tmp (size ni*nj) */
    movq    %r14, %rax
    mulq    %r15              /* rax = ni * nj */
    movq    %rax, %rcx
    movq    %r12, %rdi        /* tmp base */
    vxorpd  %ymm0, %ymm0, %ymm0
    shrq    $2, %rcx          /* number of 4-double chunks */
    testq   %rcx, %rcx
    jz      1f
0:  vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
1:  movq    %rax, %rcx
    andq    $3, %rcx
    jz      2f
    vxorpd  %xmm0, %xmm0, %xmm0
    cmpq    $1, %rcx
    je      3f
    cmpq    $2, %rcx
    je      4f
    vmovsd  %xmm0, (%rdi)
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  %xmm0, 16(%rdi)
    jmp     2f
4:  vmovsd  %xmm0, (%rdi)
    vmovsd  %xmm0, 8(%rdi)
    jmp     2f
3:  vmovsd  %xmm0, (%rdi)
2:

    /* Registers for part 1:
       %r8  = A_base
       %r9  = B_row (starts as B_base, increments by nj8 each k)
       %r10 = tmp_row
       %r11 = nk8
       %rax = nj8
       %rcx = A_col_ptr
       %rdx = k
       %rsi = i
       %rdi = j
       %r12 = tmp_base (callee-saved)
       %rbp = D_base (callee-saved)
       %r14 = ni
       %r15 = nj
       %rbx = nk
    */

    /* B_row = B_base */
    /* %r9 already holds B_base */
    /* tmp_base in %r12 */

    xorq    %rdx, %rdx        /* k = 0 */
.k_loop:
    cmpq    %rbx, %rdx
    jge     .k_loop_end

    /* A_col_ptr = A_base + k*8 */
    leaq    (%r8, %rdx, 8), %rcx
    /* tmp_row = tmp_base */
    movq    %r12, %r10

    xorq    %rsi, %rsi        /* i = 0 */
.i_loop:
    cmpq    %r14, %rsi
    jge     .i_loop_end

    /* Load a = A[i*nk + k] and broadcast */
    vmovsd  (%rcx), %xmm4
    vbroadcastsd %xmm4, %ymm4

    xorq    %rdi, %rdi        /* j = 0 */
.j_vec_loop:
    cmpq    %r15, %rdi
    jge     .j_vec_end
    vmovupd (%r9, %rdi, 8), %ymm5     /* B_row[j] */
    vmovupd (%r10, %rdi, 8), %ymm6    /* tmp_row[j] */
    vfmadd231pd %ymm5, %ymm4, %ymm6   /* tmp_row += a * B_row */
    vmovupd %ymm6, (%r10, %rdi, 8)
    addq    $4, %rdi
    jmp     .j_vec_loop
.j_vec_end:
    /* Scalar cleanup for remaining j */
    cmpq    %r15, %rdi
    jge     .j_scalar_done
.j_scalar_loop:
    vmovsd  (%r9, %rdi, 8), %xmm5
    vmovsd  (%r10, %rdi, 8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10, %rdi, 8)
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .j_scalar_loop
.j_scalar_done:

    /* Next i */
    addq    %r11, %rcx        /* A_col_ptr += nk8 */
    addq    %rax, %r10        /* tmp_row += nj8 */
    incq    %rsi
    jmp     .i_loop
.i_loop_end:

    /* Next k */
    addq    %rax, %r9         /* B_row += nj8 */
    incq    %rdx
    jmp     .k_loop
.k_loop_end:

    /* Scale tmp by alpha */
    vbroadcastsd %xmm2, %ymm2
    movq    %r12, %rdi        /* tmp base */
    movq    %r14, %rax
    mulq    %r15              /* rax = ni*nj */
    movq    %rax, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      1f
0:  vmovupd (%rdi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
1:  movq    %rax, %rcx
    andq    $3, %rcx
    jz      2f
    cmpq    $1, %rcx
    je      3f
    cmpq    $2, %rcx
    je      4f
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    vmovsd  8(%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  16(%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rdi)
    jmp     2f
4:  vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    vmovsd  8(%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    jmp     2f
3:  vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
2:

    /* ------------------------------------------------------------------ */
    /* Part 2: D = beta * D + tmp * C                                     */
    /* ------------------------------------------------------------------ */
    /* Restore C_base */
    movq    -8(%rsp), %r10    /* C_base */

    /* Scale D by beta */
    vbroadcastsd %xmm3, %ymm3
    movq    %rbp, %rdi        /* D base */
    movq    %r14, %rax
    mulq    %r13              /* rax = ni * nl */
    movq    %rax, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      1f
0:  vmovupd (%rdi), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
1:  movq    %rax, %rcx
    andq    $3, %rcx
    jz      2f
    cmpq    $1, %rcx
    je      3f
    cmpq    $2, %rcx
    je      4f
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    vmovsd  8(%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  16(%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rdi)
    jmp     2f
4:  vmovsd  (%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    vmovsd  8(%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    jmp     2f
3:  vmovsd  (%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
2:

    /* Accumulate tmp * C into D */
    /* Recompute strides */
    movq    %r15, %rcx
    shlq    $3, %rcx          /* nj8 */
    movq    %r13, %rax
    shlq    $3, %rax          /* nl8 */

    /* Registers for part 2 accumulation:
       %r8  = D_row
       %r9  = C_row
       %r10 = tmp_col_ptr (reused)
       %r11 = tmp_k_ptr
       %r12 = tmp_base
       %rbp = D_base
       %rax = nl8
       %rcx = nj8
       %rdx = k
       %rsi = i
       %rdi = j
       %r14 = ni
       %r15 = nj
       %r13 = nl
    */

    movq    %r10, %r9         /* C_row = C_base */
    movq    %r12, %r11        /* tmp_k_ptr = tmp_base */
    xorq    %rdx, %rdx        /* k = 0 */
.k2_loop:
    cmpq    %r15, %rdx
    jge     .k2_loop_end

    movq    %r11, %r10        /* tmp_col_ptr = tmp_k_ptr */
    movq    %rbp, %r8         /* D_row = D_base */
    xorq    %rsi, %rsi        /* i = 0 */
.i2_loop:
    cmpq    %r14, %rsi
    jge     .i2_loop_end

    /* Load t = tmp[i*nj + k] and broadcast */
    vmovsd  (%r10), %xmm4
    vbroadcastsd %xmm4, %ymm4

    xorq    %rdi, %rdi        /* j = 0 */
.j2_vec_loop:
    cmpq    %r13, %rdi
    jge     .j2_vec_end
    vmovupd (%r9, %rdi, 8), %ymm5     /* C_row[j] */
    vmovupd (%r8, %rdi, 8), %ymm6     /* D_row[j] */
    vfmadd231pd %ymm5, %ymm4, %ymm6   /* D_row += t * C_row */
    vmovupd %ymm6, (%r8, %rdi, 8)
    addq    $4, %rdi
    jmp     .j2_vec_loop
.j2_vec_end:
    /* Scalar cleanup for remaining j */
    cmpq    %r13, %rdi
    jge     .j2_scalar_done
.j2_scalar_loop:
    vmovsd  (%r9, %rdi, 8), %xmm5
    vmovsd  (%r8, %rdi, 8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8, %rdi, 8)
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .j2_scalar_loop
.j2_scalar_done:

    /* Next i */
    addq    %rcx, %r10        /* tmp_col_ptr += nj8 */
    addq    %rax, %r8         /* D_row += nl8 */
    incq    %rsi
    jmp     .i2_loop
.i2_loop_end:

    /* Next k */
    addq    $8, %r11          /* tmp_k_ptr += 8 */
    addq    %rax, %r9         /* C_row += nl8 */
    incq    %rdx
    jmp     .k2_loop
.k2_loop_end:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
