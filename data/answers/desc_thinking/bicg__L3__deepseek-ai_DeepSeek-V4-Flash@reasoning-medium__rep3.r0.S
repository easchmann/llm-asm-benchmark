    .text
    .globl bicg
    .type bicg, @function

bicg:
    // Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save arguments in callee-saved registers
    movq %rdi, %r12          // r12 = m
    movq %rsi, %r13          // r13 = n
    movq %rdx, %r14          // r14 = A
    movq %rcx, %r15          // r15 = s
    movq %r8, %rdi           // rdi = q
    movq %r9, %rbx           // rbx = p
    movq 16(%rbp), %rsi      // rsi = r (7th argument)

    // Zero out s[0..m-1]
    xorl %eax, %eax          // j = 0
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq %r12, %rax          // j < m ?
    jge .Lzero_tail
    vmovupd %ymm0, (%r15,%rax,8)   // s[j..j+3] = 0
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_tail:
    cmpq %r12, %rax
    jge .Lzero_done
    movq $0, (%r15,%rax,8)   // s[j] = 0
    incq %rax
    jmp .Lzero_tail
.Lzero_done:

    // Main row loop: for i = 0 to n-1
    xorq %r8, %r8            // i = 0
.Lrow_loop:
    cmpq %r13, %r8
    jge .Lend

    // row_ptr = A + i * m
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r14,%rax,8), %r9   // r9 = &A[i*m]

    // ri = r[i]
    vmovsd (%rsi,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   // ymm0 = [ri, ri, ri, ri]

    // Vector accumulator for dot product (columns 0..3, 4..7, ...)
    vxorpd %ymm1, %ymm1, %ymm1

    // Scalar accumulator for remainder columns (m % 4)
    vxorpd %xmm7, %xmm7, %xmm7

    // Column vector loop: for j = 0 .. floor(m/4)*4
    xorq %r11, %r11          // j = 0
.Lcol_loop:
    cmpq %r12, %r11          // j < m ?
    jge .Lcol_done

    // Load A[j..j+3]
    leaq (%r9,%r11,8), %rdx
    vmovupd (%rdx), %ymm2

    // Load p[j..j+3]
    leaq (%rbx,%r11,8), %rdx
    vmovupd (%rdx), %ymm3

    // Dot product accumulate: ymm1 += A * p
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    // s[j..j+3] += ri * A[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm5
    leaq (%r15,%r11,8), %rdx
    vmovupd (%rdx), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx)

    addq $4, %r11
    jmp .Lcol_loop
.Lcol_done:

    // Tail loop for remaining columns (m % 4)
    movq %r11, %rcx          // start at current j (multiple of 4)
.Ltail_loop:
    cmpq %r12, %rcx          // j < m ?
    jge .Ltail_done

    // A_val = A[i*m + j]
    movsd (%r9,%rcx,8), %xmm2
    // p_val = p[j]
    movsd (%rbx,%rcx,8), %xmm3
    // dot_tail += A_val * p_val
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm7

    // s[j] += ri * A_val
    movsd (%r9,%rcx,8), %xmm2   // reload A_val
    mulsd %xmm0, %xmm2          // ri * A_val
    movsd (%r15,%rcx,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r15,%rcx,8)

    incq %rcx
    jmp .Ltail_loop
.Ltail_done:

    // Combine dot product: reduce ymm1 and add scalar tail
    vhaddpd %xmm1, %xmm1, %xmm1   // horizontal sum of the 4 lanes -> both halves
    vaddsd %xmm7, %xmm1, %xmm1    // add scalar remainder
    vmovsd %xmm1, (%rdi,%r8,8)    // q[i] = result

    incq %r8
    jmp .Lrow_loop
.Lend:

    // Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
