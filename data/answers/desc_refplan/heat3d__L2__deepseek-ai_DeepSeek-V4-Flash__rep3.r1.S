    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    addq %rdi, %rdi          // half-steps = 2*tsteps

    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15          // bytes per i-plane

.half_step_loop:
    xchgq %rdx, %rcx         // swap src/dst

    movq $1, %r8
    leaq -2(%rsi), %r11      // n-2

.i_loop:
    cmpq %r11, %r8
    jg .next_half

    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax            // i*n*8

    movq $1, %r9
.j_loop:
    cmpq %r11, %r9
    jg .next_i

    movq %rax, %rbx
    movq %r9, %r10
    imulq %rsi, %r10
    shlq $3, %r10
    addq %r10, %rbx          // offset for line (i,j,0)

    leaq (%rdx,%rbx), %r13   // source line
    leaq (%rcx,%rbx), %r14   // dest line

    movq %r13, %rbp
    addq %r15, %rbp          // i+1
    movq %r13, %r12
    subq %r15, %r12          // i-1

    movq %rsi, %rax
    shlq $3, %rax            // n*8

    movq %r13, %rbx
    subq %rax, %rbx          // j-1
    movq %r13, %rcx
    addq %rax, %rcx          // j+1

    movq %rsi, %r10
    subq $2, %r10
    movq %r10, %rax
    andq $-4, %rax
    addq $1, %rax            // end vector k
    movq $1, %r10            // k

.vec_loop:
    cmpq %rax, %r10
    jge .scalar_loop

    vmovupd (%r13,%r10,8), %ymm0   // c
    vmovupd (%rbp,%r10,8), %ymm1   // i+1
    vmovupd (%r12,%r10,8), %ymm2   // i-1
    vmovupd (%rcx,%r10,8), %ymm3   // j+1
    vmovupd (%rbx,%r10,8), %ymm4   // j-1

    vmovupd (%r13,%r10,8), %ymm5   // k+1
    addq $1, %r10
    vmovupd (%r13,%r10,8), %ymm6
    subq $1, %r10
    vmovupd (%r13,%r10,8), %ymm7   // k-1

    vaddpd %ymm1, %ymm2, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1    // d_i

    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3    // d_j

    vaddpd %ymm6, %ymm7, %ymm6
    vsubpd %ymm0, %ymm6, %ymm6
    vsubpd %ymm0, %ymm6, %ymm6    // d_k

    vaddpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)

    addq $4, %r10
    jmp .vec_loop

.scalar_loop:
    cmpq %r11, %r10
    jge .next_j

    movsd (%r13,%r10,8), %xmm0
    movsd (%rbp,%r10,8), %xmm1   // i+1
    movsd (%r12,%r10,8), %xmm2   // i-1
    movsd (%rcx,%r10,8), %xmm3   // j+1
    movsd (%rbx,%r10,8), %xmm4   // j-1

    movsd (%r13,%r10,8), %xmm5   // k+1
    addq $1, %r10
    movsd (%r13,%r10,8), %xmm6
    subq $1, %r10
    movsd (%r13,%r10,8), %xmm7   // k-1

    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1          // d_i

    addsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3          // d_j

    addsd %xmm7, %xmm6
    subsd %xmm0, %xmm6
    subsd %xmm0, %xmm6          // d_k

    addsd %xmm3, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%r10,8)

    addq $1, %r10
    jmp .scalar_loop

.next_j:
    incq %r9
    jmp .j_loop

.next_i:
    incq %r8
    jmp .i_loop

.next_half:
    decq %rdi
    jnz .half_step_loop

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size heat3d, .-heat3d
