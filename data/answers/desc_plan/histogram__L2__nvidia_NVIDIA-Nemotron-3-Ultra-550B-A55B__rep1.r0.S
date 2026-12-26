.section .text
.globl histogram
.type histogram, @function

histogram:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12

    /* Save arguments:
       RDI = n, RSI = data, RDX = nbins, RCX = hist */
    movq    %rdx, %rbx        /* RBX = nbins */
    movq    %rcx, %r12        /* R12 = hist base pointer */

    /* ------------------------------------------------------------
     * Zero-initialize hist[0 .. nbins-1] using AVX2 (32-byte stores)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0        /* YMM0 = 0 */

    movq    %rbx, %rax
    shrq    $2, %rax                   /* RAX = nbins / 4 */
    testq   %rax, %rax
    jz      .Lzero_remainder

.Lzero_vector_loop:
    vmovdqu %ymm0, (%rcx)              /* store 4 zeros (32 bytes) */
    addq    $32, %rcx
    decq    %rax
    jnz     .Lzero_vector_loop

.Lzero_remainder:
    movq    %rbx, %rdx
    andq    $3, %rdx                   /* RDX = nbins % 4 */
    jz      .Lzero_done

.Lzero_scalar_loop:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lzero_scalar_loop

.Lzero_done:
    /* Restore hist base pointer for counting loop */
    movq    %r12, %rcx

    /* ------------------------------------------------------------
     * Main histogram loop: process 4 elements per iteration
     * ------------------------------------------------------------ */
    movq    %rdi, %rax
    shrq    $2, %rax                   /* RAX = n / 4 */
    testq   %rax, %rax
    jz      .Ltail_loop

.Lvector_loop:
    /* Load 4 data elements (scalar loads, unrolled) */
    movq    (%rsi), %r8                /* data[0] */
    movq    8(%rsi), %r9               /* data[1] */
    movq    16(%rsi), %r10             /* data[2] */
    movq    24(%rsi), %r11             /* data[3] */
    addq    $32, %rsi                  /* advance data pointer */

    /* Increment corresponding bins */
    incq    (%rcx, %r8, 8)
    incq    (%rcx, %r9, 8)
    incq    (%rcx, %r10, 8)
    incq    (%rcx, %r11, 8)

    decq    %rax
    jnz     .Lvector_loop

    /* ------------------------------------------------------------
     * Tail loop: handle remaining 1-3 elements
     * ------------------------------------------------------------ */
.Ltail_loop:
    movq    %rdi, %rdx
    andq    $3, %rdx                   /* RDX = n % 4 */
    jz      .Ldone

    cmpq    $1, %rdx
    je      .Ltail1
    cmpq    $2, %rdx
    je      .Ltail2

    /* 3 elements remaining */
    movq    (%rsi), %rax
    incq    (%rcx, %rax, 8)
    movq    8(%rsi), %rax
    incq    (%rcx, %rax, 8)
    movq    16(%rsi), %rax
    incq    (%rcx, %rax, 8)
    jmp     .Ldone

.Ltail2:
    /* 2 elements remaining */
    movq    (%rsi), %rax
    incq    (%rcx, %rax, 8)
    movq    8(%rsi), %rax
    incq    (%rcx, %rax, 8)
    jmp     .Ldone

.Ltail1:
    /* 1 element remaining */
    movq    (%rsi), %rax
    incq    (%rcx, %rax, 8)

.Ldone:
    /* Epilogue: restore callee-saved registers and return */
    popq    %r12
    popq    %rbx
    ret

.size histogram, .-histogram
