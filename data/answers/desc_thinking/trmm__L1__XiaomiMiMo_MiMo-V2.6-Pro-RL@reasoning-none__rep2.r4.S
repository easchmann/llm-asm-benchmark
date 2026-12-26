    .text
    .globl trmm
    .type trmm, @function
trmm:
    // Arguments (System V):
    //   %rdi = m
    //   %rsi = n
    //   %xmm0 = alpha (scalar)
    //   %rcx = A
    //   %r8  = B
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r11         // r11 = m
    movq %rsi, %r10         // r10 = n
    movq %rcx, %r13         // r13 = A base
    movq %r8,  %r12         // r12 = B base

    // bstride = n * 8
    leaq (%r10,%r10), %r14
    leaq (%r14,%r14), %r14
    leaq (%r14,%r14), %r14  // r14 = 8n

    // astride = m * 8
    leaq (%r11,%r11), %r15
    leaq (%r15,%r15), %r15
    leaq (%r15,%r15), %r15  // r15 = 8m

    // Broadcast alpha into ymm15 and xmm14
    vbroadcastsd %xmm0, %ymm15
    vpxor %xmm14, %xmm14, %xmm14
    vmovsd %xmm0, %xmm14, %xmm14

    xorq %r9, %r9           // r9 = i

loop_i:
    cmpq %r11, %r9
    jge end_loop_i

    // rax = &B[i][0]
    movq %r9, %rax
    imulq %r14, %rax
    addq %r12, %rax

    // vector limit = n - 4
    movq %r10, %rcx
    subq $4, %rcx

    xorq %rdx, %rdx         // rdx = j

loop_j_vec:
    cmpq %rcx, %rdx
    jg loop_j_scalar

    // r8 = &B[i][j]
    leaq (%rax,%rdx,8), %r8

    // Acc = B[i][j..j+3]
    vmovupd (%r8), %ymm0

    // ptrA = &A[i+1][i], ptrB = &B[i+1][j]
    leaq 1(%r9), %rbx       // rbx = i+1
    cmpq %r11, %rbx
    jge vec_agg

    movq %rbx, %rsi
    imulq %r15, %rsi        // (i+1)*astride
    addq %r13, %rsi
    leaq (%rsi,%r9,8), %rsi // rsi = &A[i+1][i]

    movq %rbx, %rdi
    imulq %r14, %rdi        // (i+1)*bstride
    addq %rax, %rdi
    leaq (%rdi,%rdx,8), %rdi // rdi = &B[i+1][j]

loop_k_vec:
    // ymm5 = A[k][i]
    vmovsd (%rsi), %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm5

    vfmadd231pd (%rdi), %ymm5, %ymm0 // Acc += A[k][i] * B[k][j]

    addq %r15, %rsi
    addq %r14, %rdi

    addq $1, %rbx
    cmpq %r11, %rbx
    jl loop_k_vec

vec_agg:
    vmulpd %ymm15, %ymm0, %ymm0   // Acc *= alpha
    vmovupd %ymm0, (%r8)

    addq $4, %rdx
    jmp loop_j_vec

loop_j_scalar:
    cmpq %r10, %rdx
    jge end_loop_j

    // r8 = &B[i][j]
    leaq (%rax,%rdx,8), %r8

    vmovsd (%r8), %xmm0, %xmm0    // Acc = B[i][j]

    leaq 1(%r9), %rbx
    cmpq %r11, %rbx
    jge scalar_agg

    movq %rbx, %rsi
    imulq %r15, %rsi
    addq %r13, %rsi
    leaq (%rsi,%r9,8), %rsi // rsi = &A[i+1][i]

    movq %rbx, %rdi
    imulq %r14, %rdi
    addq %rax, %rdi
    leaq (%rdi,%rdx,8), %rdi // rdi = &B[i+1][j]

loop_k_scalar:
    vmovsd (%rsi), %xmm5, %xmm5     // xmm5 = A[k][i]
    vmovsd (%rdi), %xmm6, %xmm6     // xmm6 = B[k][j]
    vfmadd231sd %xmm6, %xmm5, %xmm0 // Acc += A[k][i] * B[k][j]

    addq %r15, %rsi
    addq %r14, %rdi

    addq $1, %rbx
    cmpq %r11, %rbx
    jl loop_k_scalar

scalar_agg:
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, %xmm0, (%r8)     // B[i][j] = Acc

    incq %rdx
    jmp loop_j_scalar

end_loop_j:
    incq %r9
    jmp loop_i

end_loop_i:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .note.GNU-stack,"",@progbits
