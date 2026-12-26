/* trmm.S - AVX2 implementation of trmm */
.text
.globl trmm
.type trmm, @function
.align 16

trmm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = m
       rsi = n
       xmm0 = alpha
       rcx = A
       r8  = B
    */
    movq    %rdi, %rbx        /* m */
    movq    %rsi, %rbp        /* n */
    movq    %rcx, %r12        /* A */
    movq    %r8,  %r13        /* B */

    /* Broadcast alpha to ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Precompute strides in bytes */
    movq    %rbx, %r10
    shlq    $3, %r10          /* stride_A = m * 8 */
    movq    %rbp, %r11
    shlq    $3, %r11          /* stride_B = n * 8 */

    /* i loop */
    xorq    %r14, %r14        /* i = 0 */
.loop_i:
    cmpq    %rbx, %r14
    jge     .end_i

    /* j loop (process 4 columns at a time) */
    xorq    %r15, %r15        /* j = 0 */
.loop_j:
    cmpq    %rbp, %r15
    jge     .end_j

    /* Check if we have at least 4 columns left */
    leaq    3(%r15), %rax
    cmpq    %rbp, %rax
    jl      .vector_chunk     /* full 4-column chunk */
    /* Remainder: 1, 2, or 3 columns -> scalar fallback */
    jmp     .scalar_chunk

.vector_chunk:
    /* Load B[i, j:j+3] into ymm1 (accumulator) */
    /* Address: B + (i * n + j) * 8 */
    movq    %r14, %rax
    imulq   %rbp, %rax        /* i * n */
    addq    %r15, %rax        /* i * n + j */
    vmovupd (%r13,%rax,8), %ymm1

    /* Initialize pointers for k loop:
       k = i+1
       A_ptr = A + (i+1)*m + i
       B_row_ptr = B + (i+1)*n
    */
    leaq    1(%r14), %rcx     /* k = i+1 */
    cmpq    %rbx, %rcx
    jge     .end_k_vector     /* no k iterations if i+1 >= m */

    /* Compute initial A index: (i+1)*m + i */
    movq    %r14, %rdx
    imulq   %rbx, %rdx        /* i * m */
    addq    %rbx, %rdx        /* + m */
    addq    %r14, %rdx        /* + i */
    leaq    (%r12,%rdx,8), %rdx   /* A_ptr */

    /* Compute initial B row index: (i+1)*n */
    movq    %rcx, %rsi        /* k = i+1 */
    imulq   %rbp, %rsi        /* (i+1) * n */
    leaq    (%r13,%rsi,8), %rsi   /* B_row_ptr */

.loop_k_vector:
    /* Load A[k][i] (scalar) and broadcast to ymm2 */
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Load B[k, j:j+3] from B_row_ptr + j*8 */
    vmovupd (%rsi,%r15,8), %ymm3

    /* acc += A[k][i] * B[k, j:j+3] */
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* Increment pointers */
    addq    %r10, %rdx        /* A_ptr += m*8 */
    addq    %r11, %rsi        /* B_row_ptr += n*8 */
    incq    %rcx              /* k++ */
    cmpq    %rbx, %rcx
    jl      .loop_k_vector

.end_k_vector:
    /* Multiply accumulator by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store back to B[i, j:j+3] */
    movq    %r14, %rax
    imulq   %rbp, %rax
    addq    %r15, %rax
    vmovupd %ymm1, (%r13,%rax,8)

    /* Next chunk */
    addq    $4, %r15
    jmp     .loop_j

.scalar_chunk:
    /* Process remaining 1-3 columns with scalar code */
    movq    %r15, %r8         /* column index */
    movq    %rbp, %r9
    subq    %r15, %r9         /* remaining columns */

.scalar_col_loop:
    /* Load B[i, col] */
    movq    %r14, %rax
    imulq   %rbp, %rax        /* i * n */
    addq    %r8, %rax         /* i * n + col */
    movsd   (%r13,%rax,8), %xmm1  /* B[i][col] */

    /* k loop */
    leaq    1(%r14), %rcx     /* k = i+1 */
    cmpq    %rbx, %rcx
    jge     .end_k_scalar

    /* Initial A index: (i+1)*m + i */
    movq    %r14, %rsi
    imulq   %rbx, %rsi        /* i * m */
    addq    %rbx, %rsi        /* + m */
    addq    %r14, %rsi        /* + i */

    /* Initial B row index: (i+1)*n */
    movq    %rcx, %rdi        /* k = i+1 */
    imulq   %rbp, %rdi        /* (i+1) * n */

.loop_k_scalar:
    /* Load A[k][i] */
    movsd   (%r12,%rsi,8), %xmm2
    /* Load B[k][col] */
    leaq    (%rdi,%r8), %rax  /* k*n + col */
    movsd   (%r13,%rax,8), %xmm3
    /* Multiply and add */
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    /* Next k */
    addq    %rbx, %rsi        /* A index += m */
    addq    %rbp, %rdi        /* B row index += n */
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .loop_k_scalar

.end_k_scalar:
    /* Multiply by alpha */
    mulsd   %xmm0, %xmm1
    /* Store */
    movq    %r14, %rax
    imulq   %rbp, %rax
    addq    %r8, %rax
    movsd   %xmm1, (%r13,%rax,8)

    /* Next column */
    incq    %r8
    decq    %r9
    jnz     .scalar_col_loop

    /* Update j to n to exit loop */
    movq    %rbp, %r15
    jmp     .loop_j

.end_j:
    /* Next i */
    incq    %r14
    jmp     .loop_i

.end_i:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
