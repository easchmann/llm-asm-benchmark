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
    leaq (%r10,%r10), %r14  // 2n
    leaq (%r14,%r14), %r14  // 4n
    leaq (%r14,%r14), %r14  // 8n = bstride

    // astride = m * 8
    leaq (%r11,%r11), %r15  // 2m
    leaq (%r15,%r15), %r15  // 4m
    leaq (%r15,%r15), %r15  // 8m = astride

    // Broadcast alpha into ymm15 and xmm14
    vbroadcastsd %xmm0, %ymm15
    vmovsd %xmm0, %xmm14

    // Outer loop: i = 0 .. m-1
    xorq %r9, %r9           // r9 = i

loop_i:
    cmpq %r11, %r9
    jge end_loop_i

    // Compute &B[i][0]
    movq %r9, %rax
    imulq %r14, %rax        // rax = i * bstride
    addq %r12, %rax         // rax = &B[i][0]

    // Vector limit: n - 4
    movq %r10, %rcx
    subq $4, %rcx           // rcx = n - 4

    xorq %rdx, %rdx         // rdx = j (element index)

loop_j_vec:
    cmpq %rcx, %rdx
    jg loop_j_scalar        // if j > n-4, handle tail

    // Compute &B[i][j] into %r8
    leaq (%rax,%rdx,8), %r8

    // Acc = B[i][j..j+3]
    vmovupd (%r8), %ymm0

    // Inner sum: k = i+1 .. m-1
    cmpq %r11, %r9
    jge vec_finish_agg      // if i >= m-1, skip inner loop

    // ptrA = &A[i+1][i]
    leaq 1(%r9), %rbx       // rbx = i+1
    movq %rbx, %rsi
    imulq %r15, %rsi        // (i+1)*astride
    leaq (%r13,%rsi), %rsi
    leaq (%rsi,%r9,8), %rsi // ptrA = &A[i+1][i]

    // ptrB = &B[i+1][j]
    movq %rbx, %rdi
    imulq %r14, %rdi        // (i+1)*bstride
    addq %rax, %rdi         // &B[i+1][0]
    leaq (%rdi,%rdx,8), %rdi // ptrB = &B[i+1][j]

loop_k_vec:
    vmovapd (%rsi), %ymm4
    vbroadcastsd (%rsi), %ymm5      // ymm5 = A[k][i]
    vfmadd231pd (%rdi), %ymm5, %ymm0 // Acc += A[k][i] * B[k][j]

    addq %r15, %rsi         // ptrA += astride
    addq %r14, %rdi         // ptrB += bstride

    addq $1, %rbx
    cmpq %r11, %rbx
    jl loop_k_vec           // if k < m, continue

vec_finish_agg:
    // Acc *= alpha
    vmulpd %ymm15, %ymm0, %ymm0

    // B[i][j] = Acc
    vmovupd %ymm0, (%r8)

    addq $4, %rdx           // j += 4
    jmp loop_j_vec

loop_j_scalar:
    cmpq %r10, %rdx
    jge end_loop_j

    // Compute &B[i][j] into %r8
    leaq (%rax,%rdx,8), %r8

    // Acc = B[i][j]
    vmovsd (%r8), %xmm0

    // Inner sum: k = i+1 .. m-1
    cmpq %r11, %r9
    jge scalar_finish_agg   // if i >= m-1, skip inner loop

    // ptrA = &A[i+1][i]
    leaq 1(%r9), %rbx       // rbx = i+1
    movq %rbx, %rsi
    imulq %r15, %rsi        // (i+1)*astride
    leaq (%r13,%rsi), %rsi
    leaq (%rsi,%r9,8), %rsi // ptrA = &A[i+1][i]

    // ptrB = &B[i+1][j]
    movq %rbx, %rdi
    imulq %r14, %rdi        // (i+1)*bstride
    addq %rax, %rdi         // &B[i+1][0]
    leaq (%rdi,%rdx,8), %rdi // ptrB = &B[i+1][j]

loop_k_scalar:
    vmovsd (%rsi), %xmm5       // xmm5 = A[k][i]
    vmovsd (%rdi), %xmm6       // xmm6 = B[k][j]
    vfmadd231sd %xmm5, %xmm6, %xmm0  // xmm0 += xmm5 * xmm6

    addq %r15, %rsi         // ptrA += astride
    addq %r14, %rdi         // ptrB += bstride

    addq $1, %rbx
    cmpq %r11, %rbx
    jl loop_k_scalar

scalar_finish_agg:
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)

    incq %rdx               // j++
    jmp loop_j_scalar

end_loop_j:
    incq %r9                // i++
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
