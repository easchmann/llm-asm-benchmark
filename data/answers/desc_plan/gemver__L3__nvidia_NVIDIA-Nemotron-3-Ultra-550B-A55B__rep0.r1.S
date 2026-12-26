.section .text
.globl gemver
.type gemver,@function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack frame for alpha/beta (16 bytes) */
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)        # save alpha
    vmovsd  %xmm1, 8(%rsp)       # save beta

    /* Load stack arguments: w, x, y, z */
    movq    72(%rsp), %r14       # w
    movq    80(%rsp), %r15       # x
    movq    88(%rsp), %r12       # y
    movq    96(%rsp), %r13       # z

    /* Register setup from calling convention:
       RDI = n, RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2 */
    movq    %rdi, %rbx           # RBX = n
    movq    %rsi, %rdi           # RDI = A base (constant)
    leaq    (%rbx,%rbx,3), %r10  # R10 = n*8 (row stride in bytes)

/* ============================================================
 * Phase 1: A <- A + u1*v1^T + u2*v2^T
 * Registers:
 *   RSI = A row pointer (starts at A base, increments by R10)
 *   RDX = u1 pointer (increments by 8 each row)
 *   RCX = v1 base (constant)
 *   R8  = u2 pointer (increments by 8 each row)
 *   R9  = v2 base (constant)
 *   R11 = outer loop counter i
 *   RBP = n_vec (inner vector loop count)
 *   RAX = byte offset in inner loop
 * ============================================================ */
    xorq    %r11, %r11           # i = 0
    movq    %rdi, %rsi           # RSI = A row pointer (A base)

.Lphase1_outer:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Vector inner loop (j step 4) */
    movq    %rbx, %rbp
    shrq    $2, %rbp             # n_vec = n/4
    xorq    %rax, %rax           # byte offset
    testq   %rbp, %rbp
    jz      .Lphase1_scalar

.Lphase1_vector:
    vmovupd (%rcx,%rax), %ymm2           # v1
    vmovupd (%r9,%rax), %ymm3            # v2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%rsi,%rax), %ymm2, %ymm2    # A row
    vmovupd %ymm2, (%rsi,%rax)
    addq    $32, %rax
    decq    %rbp
    jnz     .Lphase1_vector

.Lphase1_scalar:
    cmpq    %r10, %rax
    jge     .Lphase1_next_row

.Lphase1_scalar_loop:
    vmovsd  (%rcx,%rax), %xmm2
    vmovsd  (%r9,%rax), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rsi,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax)
    addq    $8, %rax
    cmpq    %r10, %rax
    jl      .Lphase1_scalar_loop

.Lphase1_next_row:
    addq    $8, %rdx            # u1_ptr++
    addq    $8, %r8             # u2_ptr++
    addq    %r10, %rsi          # next row of A
    incq    %r11
    cmpq    %rbx, %r11
    jne     .Lphase1_outer

/* ============================================================
 * Phase 2: x <- x + z + beta * (A^T * y)
 * Step 2a: x += z (vectorized)
 * Step 2b: for each row i: x[i] += beta * dot(A[i,:], y)
 * ============================================================ */

    /* Step 2a: x += z */
    movq    %rbx, %rbp
    shrq    $2, %rbp
    xorq    %rax, %rax
    testq   %rbp, %rbp
    jz      .Lphase2_xz_scalar

.Lphase2_xz_vector:
    vmovupd (%r15,%rax), %ymm0       # x
    vaddpd  (%r13,%rax), %ymm0, %ymm0 # + z
    vmovupd %ymm0, (%r15,%rax)
    addq    $32, %rax
    decq    %rbp
    jnz     .Lphase2_xz_vector

.Lphase2_xz_scalar:
    cmpq    %r10, %rax
    jge     .Lphase2_xz_done

.Lphase2_xz_scalar_loop:
    vmovsd  (%r15,%rax), %xmm0
    vaddsd  (%r13,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax)
    addq    $8, %rax
    cmpq    %r10, %rax
    jl      .Lphase2_xz_scalar_loop

.Lphase2_xz_done:
    /* Broadcast beta */
    vmovsd  8(%rsp), %xmm9
    vbroadcastsd %xmm9, %ymm9

    /* Step 2b: x += beta * A^T * y */
    xorq    %r11, %r11           # i = 0
    movq    %rdi, %rsi           # RSI = A row pointer (A base)
    movq    %r15, %rcx           # RCX = current x element pointer

.Lphase2_outer:
    vxorpd  %ymm0, %ymm0, %ymm0  # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3  # scalar remainder accumulator

    /* Vector inner loop over columns j */
    movq    %rbx, %rbp
    shrq    $2, %rbp
    xorq    %rax, %rax
    testq   %rbp, %rbp
    jz      .Lphase2_scalar

.Lphase2_vector:
    vmovupd (%rsi,%rax), %ymm1       # A[i, j:j+3]
    vmovupd (%r12,%rax), %ymm2       # y[j:j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    decq    %rbp
    jnz     .Lphase2_vector

.Lphase2_scalar:
    cmpq    %r10, %rax
    jge     .Lphase2_hsum

.Lphase2_scalar_loop:
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r12,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    %r10, %rax
    jl      .Lphase2_scalar_loop

.Lphase2_hsum:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # sum in xmm0[0]
    vaddsd  %xmm3, %xmm0, %xmm0      # add scalar remainder
    vmulsd  %xmm9, %xmm0, %xmm0      # scale by beta
    vaddsd  (%rcx), %xmm0, %xmm0     # add x[i]
    vmovsd  %xmm0, (%rcx)            # store x[i]

    addq    %r10, %rsi               # next row of A
    addq    $8, %rcx                 # next x element
    incq    %r11
    cmpq    %rbx, %r11
    jne     .Lphase2_outer

/* ============================================================
 * Phase 3: w <- w + alpha * (A * x)
 * ============================================================ */

    /* Broadcast alpha */
    vmovsd  (%rsp), %xmm8
    vbroadcastsd %xmm8, %ymm8

    xorq    %r11, %r11           # i = 0
    movq    %rdi, %rsi           # RSI = A row pointer (A base)
    movq    %r14, %rcx           # RCX = current w element pointer

.Lphase3_outer:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm3, %xmm3, %xmm3

    /* Vector inner loop over j */
    movq    %rbx, %rbp
    shrq    $2, %rbp
    xorq    %rax, %rax
    testq   %rbp, %rbp
    jz      .Lphase3_scalar

.Lphase3_vector:
    vmovupd (%rsi,%rax), %ymm1       # A[i, j:j+3]
    vmovupd (%r15,%rax), %ymm2       # x[j:j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    decq    %rbp
    jnz     .Lphase3_vector

.Lphase3_scalar:
    cmpq    %r10, %rax
    jge     .Lphase3_hsum

.Lphase3_scalar_loop:
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r15,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    %r10, %rax
    jl      .Lphase3_scalar_loop

.Lphase3_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0      # scale by alpha
    vaddsd  (%rcx), %xmm0, %xmm0     # add w[i]
    vmovsd  %xmm0, (%rcx)            # store w[i]

    addq    %r10, %rsi
    addq    $8, %rcx
    incq    %r11
    cmpq    %rbx, %r11
    jne     .Lphase3_outer

/* ============================================================
 * Epilogue
 * ============================================================ */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
