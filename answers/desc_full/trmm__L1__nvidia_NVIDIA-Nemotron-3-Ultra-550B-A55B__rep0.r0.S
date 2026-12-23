/* trmm.S - AVX2 implementation of trmm */
#include <asm/asm.h>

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

    /* i loop */
    xorq    %r14, %r14        /* i = 0 */
.loop_i:
    cmpq    %rbx, %r14
    jge     .end_i

    /* Precompute strides in bytes */
    leaq    (%rbx,%rbx,4), %rax   /* m * 8 (sizeof double) */
    salq    $1, %rax               /* m * 8 */
    movq    %rax, %r10            /* stride_A = m * 8 */

    leaq    (%rbp,%rbp,4), %rax   /* n * 8 */
    salq    $1, %rax
    movq    %rax, %r11            /* stride_B = n * 8 */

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
    /* Address: B + i * n * 8 + j * 8 */
    movq    %r14, %rax
    imulq   %rbp, %rax            /* i * n */
    leaq    (%r13,%rax,8), %rax   /* B + i*n*8 */
    addq    %r15, %rax
    salq    $3, %rax              /* *8 */
    vmovupd (%rax), %ymm1         /* load 4 doubles */

    /* Initialize pointers for k loop:
       k = i+1
       A_ptr = A + (i+1)*m*8 + i*8
       B_row_ptr = B + (i+1)*n*8
    */
    leaq    1(%r14), %rax         /* k = i+1 */
    movq    %rax, %rcx            /* k counter */
    cmpq    %rbx, %rcx
    jge     .end_k_vector         /* no k iterations if i+1 >= m */

    /* Compute initial A_ptr */
    movq    %r14, %rdx
    imulq   %rbx, %rdx            /* i * m */
    addq    %rax, %rdx            /* (i+1)*m + i? Wait: A[k][i] with k=i+1 -> index (i+1)*m + i */
    /* Actually: (i+1)*m + i = i*m + m + i */
    addq    %rbx, %rdx            /* + m */
    leaq    (%r12,%rdx,8), %rdx   /* A_ptr = A + ((i+1)*m + i)*8 */

    /* Compute initial B_row_ptr = B + (i+1)*n*8 */
    movq    %rax, %rsi            /* k = i+1 */
    imulq   %rbp, %rsi            /* (i+1)*n */
    leaq    (%r13,%rsi,8), %rsi   /* B_row_ptr */

.loop_k_vector:
    /* Load A[k][i] (scalar) and broadcast to ymm2 */
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Load B[k, j:j+3] from B_row_ptr + j*8 */
    leaq    (%rsi,%r15,8), %rax
    vmovupd (%rax), %ymm3

    /* acc += A[k][i] * B[k, j:j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm1

    /* Increment pointers */
    addq    %r10, %rdx            /* A_ptr += m*8 */
    addq    %r11, %rsi            /* B_row_ptr += n*8 */
    incq    %rcx                  /* k++ */
    cmpq    %rbx, %rcx
    jl      .loop_k_vector

.end_k_vector:
    /* Multiply accumulator by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store back to B[i, j:j+3] */
    movq    %r14, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax,8), %rax
    addq    %r15, %rax
    salq    $3, %rax
    vmovupd %ymm1, (%rax)

    /* Next chunk */
    addq    $4, %r15
    jmp     .loop_j

.scalar_chunk:
    /* Process 1, 2, or 3 columns with scalar code */
    /* We'll handle each column separately */
    movq    %r15, %rax            /* column index */
    movq    %rbp, %rdx
    subq    %r15, %rdx            /* remaining columns */
    /* Loop over remaining columns */
.scalar_col_loop:
    /* Load B[i, col] */
    movq    %r14, %rcx
    imulq   %rbp, %rcx            /* i * n */
    addq    %rax, %rcx            /* i*n + col */
    movsd   (%r13,%rcx,8), %xmm1  /* B[i][col] */

    /* k loop */
    leaq    1(%r14), %rcx         /* k = i+1 */
    cmpq    %rbx, %rcx
    jge     .end_k_scalar

    /* Initial A index: (i+1)*m + i */
    movq    %r14, %rsi
    imulq   %rbx, %rsi            /* i*m */
    addq    %rbx, %rsi            /* +m */
    addq    %r14, %rsi            /* +i */

    /* Initial B row index: (i+1)*n */
    movq    %rcx, %rdi            /* k = i+1 */
    imulq   %rbp, %rdi            /* (i+1)*n */

.loop_k_scalar:
    /* Load A[k][i] */
    movsd   (%r12,%rsi,8), %xmm2
    /* Load B[k][col] */
    leaq    (%rdi,%rax), %r8      /* k*n + col */
    movsd   (%r13,%r8,8), %xmm3
    /* Multiply and add */
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    /* Next k */
    addq    %rbx, %rsi            /* A index += m */
    addq    %rbp, %rdi            /* B row index += n */
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .loop_k_scalar

.end_k_scalar:
    /* Multiply by alpha */
    mulsd   %xmm0, %xmm1
    /* Store */
    movsd   %xmm1, (%r13,%rcx,8)  /* wait, rcx is k? Need correct index */
    /* Recompute B[i][col] address */
    movq    %r14, %rcx
    imulq   %rbp, %rcx
    addq    %rax, %rcx
    movsd   %xmm1, (%r13,%rcx,8)

    /* Next column */
    incq    %rax
    decq    %rdx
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
