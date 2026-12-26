/* jacobi2d implementation */
.section .rodata
.align 32
.LC0:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Prologue: save callee-saved registers and align stack */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               /* align to 16 bytes */

    /* Assign arguments to callee-saved registers */
    movq %rdi, %rbp             /* tsteps */
    movq %rsi, %rbx             /* n */
    movq %rdx, %r12             /* A */
    movq %rcx, %r13             /* B */
    leaq -2(%rbx), %r14         /* m = n-2 (interior size) */
    movq %rbx, %r15
    shlq $3, %r15               /* row_size = n * 8 */

    /* Load constant 0.2 into all lanes of ymm0 */
    vbroadcastsd .LC0(%rip), %ymm0

    /* If tsteps <= 0, exit */
    testq %rbp, %rbp
    jle .Lend

.Ltstep_loop:
    /* ---------- First pass: B = 0.2 * (A + neighbours) ---------- */
    movq $1, %r10               /* i = 1 */
.Lrow1:
    cmpq %r14, %r10
    jg .Lrow1_end

    /* Compute pointers for row i */
    movq %r10, %rdi
    imulq %r15, %rdi            /* i * row_size */
    leaq (%r12,%rdi), %rsi      /* A + i*row_size */
    addq $8, %rsi               /* center column j = 1 */
    movq %rsi, %r8
    subq %r15, %r8              /* A + (i-1)*row_size + 8 */
    movq %rsi, %r9
    addq %r15, %r9              /* A + (i+1)*row_size + 8 */
    leaq (%r13,%rdi), %rcx      /* B + i*row_size */
    addq $8, %rcx               /* dest column j = 1 */

    /* Vector loop over j using 4 doubles per iteration */
    movq %r14, %rax
    shrq $2, %rax               /* vector_count = m >> 2 */
    testq %rax, %rax
    jz .Ltail1
    movq %rax, %r11             /* loop counter */
.Lvec1:
    vmovupd (%rsi), %ymm1       /* center */
    vmovupd -8(%rsi), %ymm2     /* left */
    vmovupd 8(%rsi), %ymm3      /* right */
    vmovupd (%r8), %ymm4        /* above */
    vmovupd (%r9), %ymm5        /* below */

    vaddpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm6, %ymm7, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx)

    addq $32, %rsi              /* advance by 4 doubles */
    addq $32, %r8
    addq $32, %r9
    addq $32, %rcx
    decq %r11
    jnz .Lvec1

.Ltail1:
    /* Scalar tail: handle remaining columns (0..3) */
    movq %r14, %rax
    andq $3, %rax               /* remainder */
    testq %rax, %rax
    jz .Lrow1_next

.Lscalar1:
    vmovsd (%rsi), %xmm1
    vmovsd -8(%rsi), %xmm2
    vmovsd 8(%rsi), %xmm3
    vmovsd (%r8), %xmm4
    vmovsd (%r9), %xmm5

    vaddsd %xmm1, %xmm2, %xmm6
    vaddsd %xmm3, %xmm4, %xmm7
    vaddsd %xmm6, %xmm7, %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vmovsd %xmm6, (%rcx)

    addq $8, %rsi
    addq $8, %r8
    addq $8, %r9
    addq $8, %rcx
    decq %rax
    jnz .Lscalar1

.Lrow1_next:
    incq %r10
    jmp .Lrow1
.Lrow1_end:

    /* ---------- Second pass: A = 0.2 * (B + neighbours) ---------- */
    movq $1, %r10               /* i = 1 */
.Lrow2:
    cmpq %r14, %r10
    jg .Lrow2_end

    /* Compute pointers for row i (source = B, dest = A) */
    movq %r10, %rdi
    imulq %r15, %rdi            /* i * row_size */
    leaq (%r13,%rdi), %rsi      /* B + i*row_size */
    addq $8, %rsi               /* center column j = 1 */
    movq %rsi, %r8
    subq %r15, %r8              /* B + (i-1)*row_size + 8 */
    movq %rsi, %r9
    addq %r15, %r9              /* B + (i+1)*row_size + 8 */
    leaq (%r12,%rdi), %rcx      /* A + i*row_size */
    addq $8, %rcx               /* dest column j = 1 */

    /* Vector loop over j */
    movq %r14, %rax
    shrq $2, %rax               /* vector_count = m >> 2 */
    testq %rax, %rax
    jz .Ltail2
    movq %rax, %r11             /* loop counter */
.Lvec2:
    vmovupd (%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5

    vaddpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm6, %ymm7, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx)

    addq $32, %rsi
    addq $32, %r8
    addq $32, %r9
    addq $32, %rcx
    decq %r11
    jnz .Lvec2

.Ltail2:
    /* Scalar tail */
    movq %r14, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .Lrow2_next

.Lscalar2:
    vmovsd (%rsi), %xmm1
    vmovsd -8(%rsi), %xmm2
    vmovsd 8(%rsi), %xmm3
    vmovsd (%r8), %xmm4
    vmovsd (%r9), %xmm5

    vaddsd %xmm1, %xmm2, %xmm6
    vaddsd %xmm3, %xmm4, %xmm7
    vaddsd %xmm6, %xmm7, %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vmovsd %xmm6, (%rcx)

    addq $8, %rsi
    addq $8, %r8
    addq $8, %r9
    addq $8, %rcx
    decq %rax
    jnz .Lscalar2

.Lrow2_next:
    incq %r10
    jmp .Lrow2
.Lrow2_end:

    /* Decrement tsteps and continue loop */
    decq %rbp
    jnz .Ltstep_loop

.Lend:
    /* Epilogue */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size jacobi2d, .-jacobi2d
