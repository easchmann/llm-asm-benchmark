.section .rodata
.align 32
const_0_125_vec:
    .double 0.125, 0.125, 0.125, 0.125
const_0_25_vec:
    .double 0.25, 0.25, 0.25, 0.25
const_0_125_scalar:
    .double 0.125
const_0_25_scalar:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */

    /* Compute n*n and strides */
    movq    %rsi, %rax
    imulq   %rsi, %rax            /* rax = n*n */
    imulq   $8, %rax, %r10        /* r10 = 8*n*n = stride_i (bytes) */
    leaq    (,%rsi,8), %r11       /* r11 = 8*n   = stride_j (bytes) */

    /* Loop limits */
    leaq    -5(%rsi), %r8         /* r8 = n-5 (vector loop limit) */
    leaq    -2(%rsi), %r9         /* r9 = n-2 (scalar loop limit) */

    /* Save array pointers */
    movq    %rdx, %r14            /* r14 = src (initially A) */
    movq    %rcx, %r15            /* r15 = dst (initially B) */

    /* Total iterations = 2 * tsteps */
    shlq    $1, %rdi              /* rdi = 2*tsteps (outer loop counter) */

    /* Load vector constants */
    vmovupd const_0_125_vec(%rip), %ymm7
    vmovupd const_0_25_vec(%rip),  %ymm8

/*--------------------------------------------------------------
  Outer loop: each iteration performs one stencil pass
  (alternating between A->B and B->A).
--------------------------------------------------------------*/
outer_loop:
    /*----------------------------------------------------------
      Stencil pass: read from r14 (src), write to r15 (dst)
    ----------------------------------------------------------*/
    movq    $1, %rbx              /* i = 1 */
i_loop:
    cmpq    %r9, %rbx
    jg      i_loop_end

    /* i_offset = i * stride_i */
    movq    %rbx, %rax
    imulq   %r10, %rax            /* rax = i * stride_i */

    movq    $1, %r12              /* j = 1 */
j_loop:
    cmpq    %r9, %r12
    jg      j_loop_end

    /* j_offset = j * stride_j */
    movq    %r12, %rcx
    imulq   %r11, %rcx            /* rcx = j * stride_j */

    /* Base pointers for this (i,j) */
    addq    %rcx, %rax            /* rax = i*stride_i + j*stride_j */
    leaq    (%r14,%rax), %rdx     /* rdx = src_base_ij */
    leaq    (%r15,%rax), %rsi     /* rsi = dst_base_ij */

    movq    $1, %r13              /* k = 1 */

/*---------------- Vectorized k loop (step 4) ----------------*/
vec_k_loop:
    cmpq    %r8, %r13
    jg      scalar_k_loop

    /* Addresses for this k-chunk */
    leaq    (%rdx,%r13,8), %rax      /* rax = center_src */
    leaq    (%rsi,%r13,8), %rcx      /* rcx = center_dst */

    /* Load center */
    vmovupd (%rax), %ymm0                     /* center */

    /* Load left (i-1) */
    movq    %rax, %rbp
    subq    %r10, %rbp
    vmovupd (%rbp), %ymm1                     /* left */

    /* Load right (i+1) */
    movq    %rax, %rbp
    addq    %r10, %rbp
    vmovupd (%rbp), %ymm2                     /* right */

    /* Load up (j-1) */
    movq    %rax, %rbp
    subq    %r11, %rbp
    vmovupd (%rbp), %ymm3                     /* up */

    /* Load down (j+1) */
    movq    %rax, %rbp
    addq    %r11, %rbp
    vmovupd (%rbp), %ymm4                     /* down */

    /* Load front (k-1) and back (k+1) */
    vmovupd -8(%rax), %ymm5                   /* front */
    vmovupd 8(%rax), %ymm6                    /* back */

    /* sum = left+right+up+down+front+back */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* sum *= 0.125; center *= 0.25 */
    vmulpd  %ymm7, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm0, %ymm0

    /* new = center + sum */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Store */
    vmovupd %ymm0, (%rcx)

    addq    $4, %r13
    jmp     vec_k_loop

/*---------------- Scalar k loop (remainder) -----------------*/
scalar_k_loop:
    cmpq    %r9, %r13
    jg      k_loop_end

    leaq    (%rdx,%r13,8), %rax
    leaq    (%rsi,%r13,8), %rcx

    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm5                   /* front */
    movsd   8(%rax), %xmm6                    /* back */

    /* left */
    movq    %rax, %rbp
    subq    %r10, %rbp
    movsd   (%rbp), %xmm1
    /* right */
    movq    %rax, %rbp
    addq    %r10, %rbp
    movsd   (%rbp), %xmm2
    /* up */
    movq    %rax, %rbp
    subq    %r11, %rbp
    movsd   (%rbp), %xmm3
    /* down */
    movq    %rax, %rbp
    addq    %r11, %rbp
    movsd   (%rbp), %xmm4

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    mulsd   const_0_125_scalar(%rip), %xmm1
    mulsd   const_0_25_scalar(%rip), %xmm0
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%rcx)

    incq    %r13
    jmp     scalar_k_loop

k_loop_end:
    incq    %r12
    jmp     j_loop

j_loop_end:
    incq    %rbx
    jmp     i_loop

i_loop_end:
    /* Swap src and dst for next pass */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %rdi
    jnz     outer_loop

/*--------------------------------------------------------------
  Epilogue
--------------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
