.code64
.text
.globl gemver
.type gemver, @function

gemver:
    // Args: %rdi=n, %xmm0=alpha, %xmm1=beta
    //       %rdx=A, %rcx=u1, %r8=v1, %r9=u2
    //       [rsp+8]=v2, [rsp+16]=w, [rsp+24]=x, [rsp+32]=y, [rsp+40]=z

    movq  8(%rsp), %r10       // v2
    movq  16(%rsp), %r11      // w
    movq  24(%rsp), %rbx      // x
    movq  32(%rsp), %r12      // y
    movq  40(%rsp), %r13      // z

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15           // %r15 = n

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    xorq %r14, %r14
    movq %rdx, %rax

.s1_outer:
    vbroadcastsd (%rcx, %r14, 8), %ymm2
    vbroadcastsd (%r9, %r14, 8), %ymm3

    movq %r15, %rdi
    movl %edi, %eax
    andl $-4, %eax
    shrl $2, %eax
    xorq %rsi, %rsi

    testl %eax, %eax
    jz .s1_scalar

.s1_vec:
    vmovupd (%r8, %rsi), %ymm4
    vmovupd (%r10, %rsi), %ymm5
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
    andl $3, %edi
    testl %edi, %edi
    jz .s1_next_row

.s1_scalar_loop:
    movsd (%r8, %rsi), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r10, %rsi), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    addsd (%rax, %rsi), %xmm4
    movsd %xmm4, (%rax, %rsi)
    addq $8, %rsi
    decl %edi
    jnz .s1_scalar_loop

.s1_next_row:
    incq %r14
    cmpq %r15, %r14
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
    // STEP 3: x[i] += beta * sum_j(A[j][i] * y[j])
    // For each row j: x += (beta * y[j]) * A[j][0..n-1]
    // ============================================================
    xorq %r14, %r14
    movq %rdx, %rax

.s3_outer:
    movsd  (%r12, %r14, 8), %xmm4
    mulsd  %xmm1, %xmm4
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
    incq %r14
    cmpq %r15, %r14
    je .s3_done
    movq %r15, %rdi
    shlq $3, %rdi
    addq %rdi, %rax
    jmp .s3_outer

.s3_done:

    // ============================================================
    // STEP 4: w[i] += alpha * dot(A[i][0..n-1], x)
    // ============================================================
    xorq %r14, %r14
    movq %rdx, %rax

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
    andl $3, %edi
    testl %edi, %edi
    jz .s4_reduce

.s4_scalar_loop:
    movsd (%rax, %rsi), %xmm5
    movsd (%rbx, %rsi), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    addq $8, %rsi
    decl %edi
    jnz .s4_scalar_loop

.s4_reduce:
    // Horizontal reduction: ymm4=[a,b,c,d] -> a+b+c+d
    vpshufd $0x99, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vpshufd $0x88, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    // Result is in low 64 bits of ymm4 = low 64 bits of xmm4
    mulsd %xmm0, %xmm4
    movsd (%r11, %r14, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11, %r14, 8)

    incq %r14
    cmpq %r15, %r14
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
    popq %rbp
    ret

.size gemver, .-gemver
