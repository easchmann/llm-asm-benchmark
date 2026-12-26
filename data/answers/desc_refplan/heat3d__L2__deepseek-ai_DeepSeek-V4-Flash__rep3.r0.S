/* The final, correct implementation: */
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

    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    addq %rdi, %rdi          // half-steps = 2*tsteps

    // 0.125 in ymm15
    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    // r15 = 8*n*n
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15          // bytes per i-plane

    // loop over half-steps
.half_step_loop:
    xchgq %rdx, %rcx         // swap src/dst

    // i from 1 to n-2
    movq $1, %r8
    leaq -2(%rsi), %r11      // n-2

.i_loop:
    cmpq %r11, %r8
    jg .next_half

    // base offset for i: (i*n)*8
    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax            // i*n*8

    // j from 1 to n-2
    movq $1, %r9
.j_loop:
    cmpq %r11, %r9
    jg .next_i

    // compute (i*n+j)*n*8 = rax + j*n*8
    movq %rax, %rbx
    movq %r9, %r10
    imulq %rsi, %r10
    shlq $3, %r10
    addq %r10, %rbx          // offset for line (i,j,0)

    // source line ptr
    leaq (%rdx,%rbx), %r13   // S(i,j,0)
    // dest line ptr
    leaq (%rcx,%rbx), %r14   // D(i,j,0)

    // neighbor pointers
    movq %r13, %rbp
    addq %r15, %rbp          // i+1
    movq %r13, %r12
    subq %r15, %r12          // i-1
    movq %rsi, %rax
    shlq $3, %rax            // n*8
    movq %r13, %rbx
    subq %rax, %rbx          // j-1
    movq %r13, %rcx1         // need extra reg
    addq %rax, %rcx1         // j+1

    // We'll use: r13 = centre, rbp=i+1, r12=i-1, rbx=j-1, rcx1=j+1
    // r14 = dst

    // vector end = 1 + ((n-2)&-4)
    movq %rsi, %r10
    subq $2, %r10
    movq %r10, %rax
    andq $-4, %rax
    addq $1, %rax            // end vector k
    movq $1, %r10            // k

.vec_loop:
    cmpq %rax, %r10
    jge .scalar_loop

    // load centre
    vmovupd (%r13,%r10,8), %ymm0
    // i+1
    vmovupd (%rbp,%r10,8), %ymm1
    // i-1
    vmovupd (%r12,%r10,8), %ymm2
    // j+1
    vmovupd (%rcx1,%r10,8), %ymm3
    // j-1
    vmovupd (%rbx,%r10,8), %ymm4
    // k+1
    vmovupd (%r13,%r10,8), %ymm5
    addq $1, %r10
    vmovupd (%r13,%r10,8), %ymm6
    subq $1, %r10
    // k-1
    vmovupd (%r13,%r10,8), %ymm7
    // d_i = (i+1) - 2c + (i-1)
    vaddpd %ymm1, %ymm2, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1    // d_i
    // d_j = (j+1) - 2c + (j-1)
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3    // d_j
    // d_k = (k+1) - 2c + (k-1)
    vaddpd %ymm6, %ymm7, %ymm6
    vsubpd %ymm0, %ymm6, %ymm6
    vsubpd %ymm0, %ymm6, %ymm6    // d_k
    // sum = d_i + d_j + d_k
    vaddpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1
    // result = c + 0.125*sum
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)
    addq $4, %r10
    jmp .vec_loop

.scalar_loop:
    cmpq %r11, %r10         // n-2
    jge .next_j
    // scalar compute
    movsd (%r13,%r10,8), %xmm0
    // i+1
    movsd (%rbp,%r10,8), %xmm1
    // i-1
    movsd (%r12,%r10,8), %xmm2
    // j+1
    movsd (%rcx1,%r10,8), %xmm3
    // j-1
    movsd (%rbx,%r10,8), %xmm4
    // k+1
    movsd (%r13,%r10,8), %xmm5
    addq $1, %r10
    movsd (%r13,%r10,8), %xmm6
    subq $1, %r10
    // k-1
    movsd (%r13,%r10,8), %xmm7

    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd %xmm7, %xmm6
    subsd %xmm0, %xmm6
    subsd %xmm0, %xmm6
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
