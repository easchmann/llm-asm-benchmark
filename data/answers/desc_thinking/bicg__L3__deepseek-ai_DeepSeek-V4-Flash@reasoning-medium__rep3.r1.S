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

    // Save arguments in callee-saved / safe registers
    movq %rdi, %r12          // r12 = m
    movq %rsi, %r13          // r13 = n
    movq %rdx, %r14          // r14 = A
    movq %rcx, %r15          // r15 = s
    movq %r8, %rdi           // rdi = q
    movq %r9, %rbx           // rbx = p
    movq 16(%rbp), %rsi      // rsi = r (7th argument)

    // Zero out s[0..m-1], avoiding overrun
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0

    jmp .Lzero_test
.Lzero_vec:
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
.Lzero_test:
    leaq 4(%rax), %rdx
    cmpq %r12, %rdx
    jle .Lzero_vec

.Lzero_tail:
    cmpq %r12, %rax
    jge .Lzero_done
    movq $0, (%r15,%rax,8)
    incq %rax
    jmp .Lzero_tail
.Lzero_done:

    // Outer loop: for i = 0 .. n-1
    xorq %r8, %r8            // r8 = i
.Lrow_loop:
    cmpq %r13, %r8
    jge .Lend

    // ri = r[i], broadcast to 4 lanes
    vmovsd (%rsi,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    // row pointer = A + i*m
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r14,%rax,8), %rdx // rdx = &A[i*m]

    // Vector accumulator for q[i]
    vxorpd %ymm1, %ymm1, %ymm1
    // Scalar tail accumulator for q[i]
    vxorpd %xmm7, %xmm7, %xmm7

    // Column loop: j = 0 .. m-1, vector part
    xorq %rcx, %rcx          // rcx = j
    jmp .Lcol_test

.Lcol_vec:
    // A[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm2
    // p[j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm3

    // q accumulator += A * p
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    // s[j..j+3] += ri * A
    vmulpd %ymm0, %ymm2, %ymm5
    vmovupd (%r15,%rcx,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rcx,8)

    addq $4, %rcx
.Lcol_test:
    leaq 4(%rcx), %rax
    cmpq %r12, %rax
    jle .Lcol_vec

    // Tail loop for remaining columns
.Lcol_tail:
    cmpq %r12, %rcx
    jge .Lcol_done

    // a = A[i*m + j]
    movsd (%rdx,%rcx,8), %xmm2
    // p = p[j]
    movsd (%rbx,%rcx,8), %xmm3

    // tail_acc += a * p
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm7

    // s[j] += ri * a
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%r15,%rcx,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r15,%rcx,8)

    incq %rcx
    jmp .Lcol_tail

.Lcol_done:
    // Reduce the 4-lane vector accumulator and add scalar tail
    vextractf128 $1, %ymm1, %xmm2   // xmm2 = high 128 bits
    vaddpd %xmm2, %xmm1, %xmm1     // xmm1 = [a+c, b+d]
    vhaddpd %xmm1, %xmm1, %xmm1    // xmm1[0] = a+b+c+d
    vaddsd %xmm7, %xmm1, %xmm1     // add scalar remainder

    vmovsd %xmm1, (%rdi,%r8,8)     // q[i] = dot product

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
