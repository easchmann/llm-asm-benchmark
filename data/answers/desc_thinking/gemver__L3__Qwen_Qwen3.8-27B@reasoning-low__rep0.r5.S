.code64
.text
.globl gemver
.type gemver, @function

gemver:
    // System V calling convention:
    // %rdi = n, %xmm0 = alpha, %xmm1 = beta
    // %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    // [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z

    // Save stack arguments
    movq  8(%rsp),  %r10      // w
    movq  16(%rsp), %rbx      // x
    movq  24(%rsp), %r12      // y
    movq  32(%rsp), %r13      // z

    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Set up
    movq %rdi, %r15           // n
    movq %rsi, %r14           // A base pointer

    // u1 in %rdx, v1 in %rcx, u2 in %r8, v2 in %r9

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    movq %r14, %rax           // rax = current row of A
    xorq %r11, %r11           // r11 = i (row index)

.s1_outer:
    vbroadcastsd (%rdx, %r11, 8), %ymm2   // ymm2 = u1[i]
    vbroadcastsd (%r8,  %r11, 8), %ymm3   // ymm3 = u2[i]

    movq %r15, %rdi
    movl %edi, %eax
    andl $-4, %eax
    shrl $2, %eax             // eax = n/4 (integer)
    xorq %rsi, %rsi           // rsi = byte offset in row

    testl %eax, %eax
    jz .s1_scalar

.s1_vec:
    vmovupd (%rcx, %rsi), %ymm4
    vmovupd (%r9,  %rsi), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%rax, %rsi), %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rax, %rsi)
    addq $32, %rsi
    decl %eax
    jnz .s1_vec

.s1_scalar:
    movq %r15, %rdi
    andl $3, %edi
    testl %edi, %edi
    jz .s1_next_row

.s1_scalar_loop:
    movsd (%rcx, %rsi), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9, %rsi), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd (%rax, %rsi), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rax, %rsi)
    addq $8, %rsi
    decl %edi
    jnz .s1_scalar_loop

.s1_next_row:
    incq %r11
    cmpq %r15, %r11
    je .s1_done
    movq %r15, %rdi
    shlq $3, %rdi
    addq %rdi, %rax
    jmp .s1_outer

.s1_done:

    // ============================================================
    // STEP 2: x[i] += z[i]
    // ============================================================
    movq %r15, %rdi
    movl %edi, %eax
    andl $-4, %eax
    shrl $2, %eax
    xorq %rsi, %rsi

    testl %eax, %eax
    jz .s2_scalar

.s2_vec:
    vmovupd (%r13, %rsi), %ymm4
    vmovupd (%rbx, %rsi), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx, %rsi)
    addq $32, %rsi
    decl %eax
    jnz .s2_vec

.s2_scalar:
    movq %r15, %rdi
    andl $3, %edi
    testl %edi, %edi
    jz .s2_done

.s2_scalar_loop:
    movsd (%r13, %rsi), %xmm4
    movsd (%rbx, %rsi), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rbx, %rsi)
    addq $8, %rsi
    decl %edi
    jnz .s2_scalar_loop

.s2_done:

    // ============================================================
    // STEP 3: x[i] += beta * (A^T * y)[i]
    //         i.e. for each row j: x += (beta * y[j]) * A[j]
    // ============================================================
    movq %r14, %rax
    xorq %r11, %r11

.s3_outer:
    movsd  (%r12, %r11, 8), %xmm4
    mulsd  %xmm1, %xmm4              // beta * y[j]
    vbroadcastsd %xmm4, %ymm4

    movq %r15, %rdi
    movl %edi, %eax
    andl $-4, %eax
    shrl $2, %eax
    xorq %rsi, %rsi

    testl %eax, %eax
    jz .s3_scalar

.s3_vec:
    vmovupd (%rax, %rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%rbx, %rsi), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx, %rsi)
    addq $32, %rsi
    decl %eax
    jnz .s3_vec

.s3_scalar:
    movq %r15, %rdi
    andl $3, %edi
    testl %edi, %edi
    jz .s3_next_row

.s3_scalar_loop:
    movsd (%rax, %rsi), %xmm5
    mulsd %xmm4, %xmm5
    movsd (%rbx, %rsi), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx, %rsi)
    addq $8, %rsi
    decl %edi
    jnz .s3_scalar_loop

.s3_next_row:
    incq %r11
    cmpq %r15, %r11
    je .s3_done
    movq %r15, %rdi
    shlq $3, %rdi
    addq %rdi, %rax
    jmp .s3_outer

.s3_done:

    // ============================================================
    // STEP 4: w[i] += alpha * dot(A[i], x)
    // ============================================================
    movq %r14, %rax
    xorq %r11, %r11

.s4_outer:
    vxorpd %ymm4, %ymm4, %ymm4

    movq %r15, %rdi
    movl %edi, %eax
    andl $-4, %eax
    shrl $2, %eax
    xorq %rsi, %rsi

    testl %eax, %eax
    jz .s4_scalar

.s4_vec:
    vmovupd (%rax, %rsi), %ymm5
    vmovupd (%rbx, %rsi), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq $32, %rsi
    decl %eax
    jnz .s4_vec

.s4_scalar:
    movq %r15, %rdi
    andl $3, %edi
    testl %edi, %edi
    jz .s4_reduce

.s4_scalar_loop:
    movsd (%rax, %rsi), %xmm5
    mulsd (%rbx, %rsi), %xmm5
    addsd %xmm5, %xmm4
    addq $8, %rsi
    decl %edi
    jnz .s4_scalar_loop

.s4_reduce:
    // Horizontal sum of ymm4: [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4      // low 128: [a+c, b+d]
    vpermilpd $1, %xmm4, %xmm5       // [b+d, a+c]
    vaddpd  %xmm5, %xmm4, %xmm4      // [a+b+c+d, ...]

    mulsd %xmm0, %xmm4               // alpha * sum
    movsd (%r10, %r11, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10, %r11, 8)     // w[i] += alpha * sum

    incq %r11
    cmpq %r15, %r11
    je .done
    movq %r15, %rdi
    shlq $3, %rdi
    addq %rdi, %rax
    jmp .s4_outer

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemver, .-gemver
