    .text
    .globl trmm
    .type trmm, @function
trmm:
    // Save callee-saved registers (System V ABI)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Arguments:
    //   %rdi = m
    //   %rsi = n
    //   %xmm0 = alpha
    //   %rcx = A
    //   %r8  = B
    movq %rdi, %r11         // r11 = m
    movq %rsi, %r10         // r10 = n
    movq %rcx, %r13         // r13 = A base
    movq %r8,  %r12         // r12 = B base

    // Precompute strides in bytes
    // bstride = n * 8
    leaq (%r10, %r10), %r14 // 2n
    leaq (%r14, %r14), %r14 // 4n
    leaq (%r14, %r14), %r14 // 8n = bstride

    // astride = m * 8
    leaq (%r11, %r11), %r15 // 2m
    leaq (%r15, %r15), %r15 // 4m
    leaq (%r15, %r15), %r15 // 8m = astride

    // Broadcast alpha into ymm15
    vbroadcastsd %xmm0, %ymm15

    // Outer loop: i = 0 .. m-1
    xorl %ecx, %ecx         // rcx = i

loop_i:
    cmpq %r11, %rcx
    jge end_loop_i

    // Compute &B[i][0]
    movq %rcx, %rdx
    imulq %r14, %rdx        // rdx = i * bstride
    leaq (%r12, %rdx), %rbx // rbx = &B[i][0]

    // j loop: 0 .. n-1
    xorl %eax, %eax         // rax = j

    // Vector limit: n - 3
    movq %r10, %rsi
    subq $3, %rsi           // rsi = n - 3

loop_j_vec:
    cmpq %rsi, %rax
    jg loop_j_scalar        // if j > n-4, handle tail

    // Acc = B[i][j..j+3]
    vmovupd (%rbx, %rax, 8), %ymm0

    // Inner sum: k = m-1 down to i+1
    movq %r11, %r9
    decq %r9                // r9 = m - 1 (k initial)
    cmpq %rcx, %r9
    jle vec_finish_agg      // if m-1 <= i, skip inner loop

    // ptrA = &A[m-1][i]
    movq %r9, %rdx
    imulq %r15, %rdx        // (m-1)*astride
    leaq (%r13, %rdx), %rdi // A + (m-1)*astride
    leaq (%rdi, %rcx, 8), %rdi // ptrA = &A[m-1][i]

    // ptrB = &B[m-1][j]
    movq %r9, %rdx
    imulq %r14, %rdx        // (m-1)*bstride
    leaq (%r12, %rdx), %r8  // B + (m-1)*bstride
    leaq (%r8, %rax, 8), %r8   // ptrB = &B[m-1][j]

loop_k_vec:
    vbroadcastsd (%rdi), %ymm5      // ymm5 = A[k][i]
    vfmadd231pd (%r8), %ymm5, %ymm0 // Acc += A[k][i] * B[k][j]

    decq %r9                // k--
    subq %r15, %rdi         // ptrA -= astride
    subq %r14, %r8          // ptrB -= bstride

    cmpq %rcx, %r9
    jg loop_k_vec           // if k > i, continue

vec_finish_agg:
    // Acc *= alpha
    vmulpd %ymm15, %ymm0, %ymm0

    // B[i][j] = Acc
    vmovupd %ymm0, (%rbx, %rax, 8)

    addq $4, %rax           // j += 4
    jmp loop_j_vec

loop_j_scalar:
    cmpq %r10, %rax
    jge end_loop_j

    // Acc = B[i][j]
    vmovsd (%rbx, %rax, 8), %xmm0

    // Inner sum: k = m-1 down to i+1
    movq %r11, %r9
    decq %r9                // r9 = m - 1
    cmpq %rcx, %r9
    jle scalar_finish_agg

    // ptrA = &A[m-1][i]
    movq %r9, %rdx
    imulq %r15, %rdx
    leaq (%r13, %rdx), %rdi
    leaq (%rdi, %rcx, 8), %rdi

    // ptrB = &B[m-1][j]
    movq %r9, %rdx
    imulq %r14, %rdx
    leaq (%r12, %rdx), %r8
    leaq (%r8, %rax, 8), %r8

loop_k_scalar:
    vmovsd (%rdi), %xmm5       // xmm5 = A[k][i]
    vmovsd (%r8), %xmm6        // xmm6 = B[k][j]
    vfmadd231sd %xmm6, %xmm5, %xmm0

    decq %r9
    subq %r15, %rdi
    subq %r14, %r8

    cmpq %rcx, %r9
    jg loop_k_scalar

scalar_finish_agg:
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx, %rax, 8)

    incq %rax               // j++
    jmp loop_j_scalar

end_loop_j:
    incq %rcx               // i++
    jmp loop_i

end_loop_i:
    // Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .note.GNU-stack,"",@progbits
