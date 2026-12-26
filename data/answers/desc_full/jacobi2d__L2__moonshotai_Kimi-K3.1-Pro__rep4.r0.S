    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * r12 = remaining time steps
     * r13 = n
     * r14 = source matrix for the current half-step
     * r15 = destination matrix for the current half-step
     * rbp = row stride in bytes
     */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    leaq    (,%r13,8), %rbp

    /*
     * There are n-2 interior columns.  r8 is the byte offset of the
     * first column handled by the scalar tail.  r9 is the byte offset
     * of the first border column after the interior.
     */
    movq    %r13, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    shlq    $3, %rax
    movq    %rax, %r8
    leaq    -8(,%r13,8), %r9

    vbroadcastsd .LC0(%rip), %ymm2

.Ltime_loop:
    movl    $2, %ebx              /* A -> B, then B -> A */

.Lpass_loop:
    /*
     * Start at interior row 1.
     * rdx = source row i-1
     * rsi = source row i
     * rcx = source row i+1
     * rdi = destination row i
     */
    movq    %r14, %rdx
    leaq    (%r14,%rbp), %rsi
    leaq    (%rsi,%rbp), %rcx
    leaq    (%r15,%rbp), %rdi

    movq    %r13, %r10
    subq    $2, %r10              /* number of interior rows */

.Lrow_loop:
    movl    $8, %eax              /* byte offset of column 1 */

.Lvector_loop:
    cmpq    %r8, %rax
    je      .Lscalar_loop

    /* Four adjacent columns, with the specified summation order. */
    vmovupd (%rsi,%rax), %ymm0     /* center */
    vmovupd -8(%rsi,%rax), %ymm1   /* left */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rsi,%rax), %ymm1    /* right */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rcx,%rax), %ymm1     /* row i+1 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdx,%rax), %ymm1     /* row i-1 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)

    addq    $32, %rax
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %r9, %rax
    je      .Lrow_done

    vmovsd  (%rsi,%rax), %xmm0
    vaddsd  -8(%rsi,%rax), %xmm0, %xmm0
    vaddsd  8(%rsi,%rax), %xmm0, %xmm0
    vaddsd  (%rcx,%rax), %xmm0, %xmm0
    vaddsd  (%rdx,%rax), %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax)

    addq    $8, %rax
    jmp     .Lscalar_loop

.Lrow_done:
    addq    %rbp, %rdx
    addq    %rbp, %rsi
    addq    %rbp, %rcx
    addq    %rbp, %rdi
    decq    %r10
    jnz     .Lrow_loop

    xchgq   %r14, %r15
    decl    %ebx
    jnz     .Lpass_loop

    decq    %r12
    jnz     .Ltime_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
