    .text
    .globl bicg
    .type bicg, @function
bicg:
    // prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=(rbp+16)
    mov %rdi, %r10       // m
    mov %rsi, %r11       // n
    mov %rdx, %r12       // A
    mov %rcx, %r14       // s
    mov %r8,  %r13       // q
    mov %r9,  %rbx       // p
    mov 16(%rbp), %r15   // r

    // zero s[0..m-1] using rep stosq
    mov %r10, %rcx       // count = m
    mov %r14, %rsi       // dest = s
    xor %eax, %eax
    rep stosq

    // precompute row stride (bytes) = m * 8
    mov %r10, %r8
    shl $3, %r8

    // row index i = 0
    xor %r9d, %r9d

.row_loop:
    cmp %r9, %r11
    jge .row_loop_end

    // broadcast r[i] to ymm8
    mov %r9, %rax
    shl $3, %rax
    add %r15, %rax
    vbroadcastsd (%rax), %ymm8

    // clear accumulator vector (dot product)
    vxorpd %ymm3, %ymm3, %ymm3

    // column index j = 0
    xor %esi, %esi

.vec_loop:
    // while (j + 4 <= m)
    mov %rsi, %rax
    add $4, %rax
    cmp %rax, %r10
    jl .vec_loop_end

    // load row[j..j+3] and p[j..j+3]
    vmovupd (%r12,%rsi,8), %ymm1
    vmovupd (%rbx,%rsi,8), %ymm2

    // dot product: ymm3 += row * p
    vmulpd %ymm2, %ymm1, %ymm0
    vaddpd %ymm0, %ymm3, %ymm3

    // update s[j..j+3] += r[i] * row
    vmovupd (%r14,%rsi,8), %ymm4
    vmulpd %ymm8, %ymm1, %ymm0
    vaddpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rsi,8)

    add $4, %rsi
    jmp .vec_loop

.vec_loop_end:
    // scalar tail for remaining columns
    vxorpd %xmm6, %xmm6, %xmm6   // scalar sum for dot product

.tail_loop:
    cmp %rsi, %r10
    jge .tail_loop_end

    // row[j], p[j]
    vmovsd (%r12,%rsi,8), %xmm1
    vmovsd (%rbx,%rsi,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6

    // s[j] += r[i] * row[j]
    vmovsd (%r14,%rsi,8), %xmm4
    vmulsd %xmm8, %xmm1, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rsi,8)

    inc %rsi
    jmp .tail_loop

.tail_loop_end:
    // combine vector partial sums and scalar sum
    vextractf128 $1, %ymm3, %xmm0   // high two doubles
    vaddpd %xmm3, %xmm0, %xmm0      // [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm1     // xmm1[0] = sum of four
    vaddsd %xmm1, %xmm6, %xmm0      // total dot product

    // store q[i]
    mov %r9, %rax
    shl $3, %rax
    add %r13, %rax
    vmovsd %xmm0, (%rax)

    // next row: advance row pointer
    add %r8, %r12
    inc %r9
    jmp .row_loop

.row_loop_end:
    // epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size bicg, .-bicg
