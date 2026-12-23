/* jacobi1d implementation for x86-64, AT&T syntax */
    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* Save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, %r12          /* tsteps */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* B */

    /* m = n - 2 (interior points count) */
    movq %r13, %rbx
    subq $2, %rbx

    /* Load vector constant 1/3 into %ymm7 */
    vmovupd .LC1(%rip), %ymm7

    /* Check if any steps are needed */
    cmpq $0, %r12
    jle .Lend

.Ltloop:
    /* ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---- */

    /* Compute m/4 and m%4 */
    xorq %rdx, %rdx
    movq %rbx, %rax
    movq $4, %rcx
    divq %rcx
    movq %rax, %r10          /* r10 = block_count */
    movq %rdx, %r11          /* r11 = remainder */

    /* Process vector blocks (if any) */
    testq %r10, %r10
    jz .Lblocks_done_B
    movq %r14, %rsi          /* source pointer = A (for A[i-1]) */
    leaq 8(%r15), %rdi       /* dest pointer = B[1] */
    xorq %r9, %r9
.Lblock_loop_B:
    vmovupd (%rsi), %ymm0    /* A[i-1..i+2] */
    vmovupd 8(%rsi), %ymm1   /* A[i..i+3]   */
    vmovupd 16(%rsi), %ymm2  /* A[i+1..i+4] */
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)    /* store to B[i..i+3] */
    addq $32, %rsi
    addq $32, %rdi
    incq %r9
    cmpq %r10, %r9
    jl .Lblock_loop_B

.Lblocks_done_B:
    /* Handle remainder scalar */
    movq %r10, %rax
    shlq $2, %rax
    incq %rax                /* start_i = block_count*4 + 1 */
    cmpq %rbx, %rax
    jg .Lpass2_start

    leaq -8(%r14,%rax,8), %rsi /* &A[start_i-1] */
    leaq (%r15,%rax,8), %rdi   /* &B[start_i] */
.Lscalar_loop_B:
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd .LC1(%rip), %xmm1
    movsd %xmm1, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    incq %rax
    cmpq %rbx, %rax
    jle .Lscalar_loop_B

.Lpass2_start:
    /* ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---- */

    /* Recompute block_count and remainder */
    xorq %rdx, %rdx
    movq %rbx, %rax
    movq $4, %rcx
    divq %rcx
    movq %rax, %r10
    movq %rdx, %r11

    /* Vector blocks */
    testq %r10, %r10
    jz .Lblocks_done_A
    movq %r15, %rsi          /* source pointer = B (for B[i-1]) */
    leaq 8(%r14), %rdi       /* dest pointer = A[1] */
    xorq %r9, %r9
.Lblock_loop_A:
    vmovupd (%rsi), %ymm0    /* B[i-1..i+2] */
    vmovupd 8(%rsi), %ymm1   /* B[i..i+3]   */
    vmovupd 16(%rsi), %ymm2  /* B[i+1..i+4] */
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)    /* store to A[i..i+3] */
    addq $32, %rsi
    addq $32, %rdi
    incq %r9
    cmpq %r10, %r9
    jl .Lblock_loop_A

.Lblocks_done_A:
    /* Scalar remainder */
    movq %r10, %rax
    shlq $2, %rax
    incq %rax                /* start_i */
    cmpq %rbx, %rax
    jg .Lstep_done

    leaq -8(%r15,%rax,8), %rsi /* &B[start_i-1] */
    leaq (%r14,%rax,8), %rdi   /* &A[start_i] */
.Lscalar_loop_A:
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd .LC1(%rip), %xmm1
    movsd %xmm1, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    incq %rax
    cmpq %rbx, %rax
    jle .Lscalar_loop_A

.Lstep_done:
    decq %r12
    jnz .Ltloop

.Lend:
    /* Restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
.LC1:
    .double 0.3333333333333333333333333
    .double 0.3333333333333333333333333
    .double 0.3333333333333333333333333
    .double 0.3333333333333333333333333

    .section .note.GNU-stack,"",@progbits
    .size jacobi1d, .-jacobi1d
