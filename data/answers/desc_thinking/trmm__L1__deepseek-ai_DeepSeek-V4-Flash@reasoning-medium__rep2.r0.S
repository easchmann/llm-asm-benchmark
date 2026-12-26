    .text
    .globl trmm
    .type trmm, @function
trmm:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq %rdi, %r15          // m
    movq %rsi, %r14          // n
    movq %rdx, %r13          // A
    movq %rcx, %r12          // B
    vmovsd %xmm0, %xmm3      // alpha (kept in xmm3)

    xor %ebx, %ebx           // i = 0

.Louter_i:
    cmp %r15, %rbx
    jge .Lend

    // row_i_ptr = B + i * n * 8
    movq %r12, %r10
    movq %rbx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r10

    xor %r11d, %r11d         // j = 0

.Lloop_j:
    movq %r11, %rax
    cmp %r14, %rax
    jge .Lnext_i
    leaq 4(%r11), %rax
    cmp %r14, %rax
    jg .Lscalar_j

    // ---- Vector block: j, j+1, j+2, j+3 ----
    vmovupd (%r10,%r11,8), %ymm0   // accumulate B[i][j..j+3]

    // k_count = m - i - 1
    movq %r15, %rax
    subq %rbx, %rax
    decq %rax
    jz .Lvector_multiply            // if no k, skip

    movq %rax, %rcx                 // k_count

    // pA = A + ((i+1)*m + i) * 8
    movq %r15, %rax
    movq %rbx, %rdx
    incq %rdx
    imulq %rax, %rdx
    addq %rbx, %rdx
    shlq $3, %rdx
    leaq (%r13,%rdx), %r8

    // pB = B + (i+1)*n * 8
    movq %r14, %rax
    movq %rbx, %rdx
    incq %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    leaq (%r12,%rdx), %r9

.Lvector_k_loop:
    vmovsd (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    // advance: A += m*8, B += n*8
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %r8
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r9

    decq %rcx
    jnz .Lvector_k_loop

.Lvector_multiply:
    vbroadcastsd %xmm3, %ymm4
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)

    addq $4, %r11
    jmp .Lloop_j

// ---- Scalar tail ----
.Lscalar_j:
    // process remaining columns (j..n-1)
.Lscalar_j_loop:
    cmp %r14, %r11
    jge .Lnext_i

    // sum = B[i][j]
    movsd (%r10,%r11,8), %xmm0

    // k_count = m - i - 1
    movq %r15, %rax
    subq %rbx, %rax
    decq %rax
    jz .Lscalar_multiply

    movq %rax, %rcx                 // k_count

    // pA = A + ((i+1)*m + i)*8
    movq %r15, %rax
    movq %rbx, %rdx
    incq %rdx
    imulq %rax, %rdx
    addq %rbx, %rdx
    shlq $3, %rdx
    leaq (%r13,%rdx), %r8

    // pB = B + (i+1)*n*8
    movq %r14, %rax
    movq %rbx, %rdx
    incq %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    leaq (%r12,%rdx), %r9

.Lscalar_k_loop:
    movsd (%r8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    addsd %xmm1, %xmm0

    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %r8
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r9

    decq %rcx
    jnz .Lscalar_k_loop

.Lscalar_multiply:
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%r10,%r11,8)

    incq %r11
    jmp .Lscalar_j_loop

.Lnext_i:
    incq %rbx
    jmp .Louter_i

.Lend:
    vzeroupper
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
