    .section .rodata
    .p2align 3
.LC_0_2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Persistent arguments and derived values. */
    movq    %rdi, %r12              /* r12 = remaining time steps */
    movq    %rsi, %r13              /* r13 = n */
    movq    %rdx, %r14              /* r14 = A */
    movq    %rcx, %r15              /* r15 = B */

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = row stride in bytes */
    leaq    -8(%rbx), %rbp          /* one-past-last interior column offset */

    /*
     * Interior columns start at byte offset 8.  There are n-2 of them.
     * rcx is the offset at which vector processing ends and scalar tail
     * processing begins.
     */
    movq    %rsi, %rax
    subq    $2, %rax
    shrq    $2, %rax                /* number of four-double vectors */
    shlq    $5, %rax                /* 32 bytes per vector */
    addq    $8, %rax
    movq    %rax, %rcx

    vbroadcastsd .LC_0_2(%rip), %ymm7

.Ltime_loop:
    /* First pass: B = stencil(A). */
    movq    %r14, %rdi              /* source base */
    movq    %r15, %rsi              /* destination base */

.Lpass_setup:
    leaq    (%rdi,%rbx), %r8        /* source row i */
    leaq    (%rsi,%rbx), %r9        /* destination row i */
    movq    %rdi, %r10              /* source row i-1 */
    leaq    (%rdi,%rbx,2), %r11     /* source row i+1 */
    leaq    -2(%r13), %rdx          /* n-2 interior rows */

.Lrow_loop:
    movq    $8, %rax                /* byte offset of column j=1 */
    cmpq    %rcx, %rax
    jae     .Lscalar_loop

.Lvector_loop:
    /* Preserve the expression's summation order:
       center, left, right, lower row, upper row. */
    vmovupd (%r8,%rax), %ymm0
    vaddpd  -8(%r8,%rax), %ymm0, %ymm0
    vaddpd  8(%r8,%rax), %ymm0, %ymm0
    vaddpd  (%r11,%rax), %ymm0, %ymm0
    vaddpd  (%r10,%rax), %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)

    addq    $32, %rax
    cmpq    %rcx, %rax
    jb      .Lvector_loop

.Lscalar_loop:
    cmpq    %rbp, %rax
    jae     .Lrow_done

    vmovsd  (%r8,%rax), %xmm0
    vaddsd  -8(%r8,%rax), %xmm0, %xmm0
    vaddsd  8(%r8,%rax), %xmm0, %xmm0
    vaddsd  (%r11,%rax), %xmm0, %xmm0
    vaddsd  (%r10,%rax), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax)

    addq    $8, %rax
    jmp     .Lscalar_loop

.Lrow_done:
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    addq    %rbx, %r11
    subq    $1, %rdx
    jne     .Lrow_loop

    /* After the A->B pass, run the same loop with source and destination
       exchanged to perform B->A.  After that pass, finish this time step. */
    cmpq    %r14, %rdi
    jne     .Ltime_step_done
    movq    %r15, %rdi
    movq    %r14, %rsi
    jmp     .Lpass_setup

.Ltime_step_done:
    subq    $1, %r12
    jne     .Ltime_loop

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
