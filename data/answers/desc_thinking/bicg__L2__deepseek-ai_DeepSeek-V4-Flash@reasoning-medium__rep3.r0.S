.text
.globl bicg
.type bicg, @function

bicg:
    // Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    // r pointer is at 56(%rsp) after pushes (originally at 8(%rsp))
    mov 56(%rsp), %r10          // r10 = r

    // Zero out s (vector + scalar remainder)
    vxorps %ymm0, %ymm0, %ymm0  // zero vector
    mov %rcx, %rax              // rax = s
    mov %rdi, %r13              // r13 = m (copy)
    jmp .Lzero_check
.Lzero_loop:
    vmovupd %ymm0, (%rax)
    add $32, %rax
    sub $4, %r13
.Lzero_check:
    cmp $4, %r13
    jge .Lzero_loop

    xorps %xmm1, %xmm1          // scalar zero
    jmp .Lzero_rem_check
.Lzero_rem_loop:
    movsd %xmm1, (%rax)
    add $8, %rax
    sub $1, %r13
.Lzero_rem_check:
    test %r13, %r13
    jnz .Lzero_rem_loop

    // Prepare outer loop
    mov %rsi, %r14              // r14 = n (outer counter)
    mov %rdi, %rbx              // rbx = m
    shl $3, %rbx               // rbx = m * 8 (row stride)
    mov %rdx, %r12              // r12 = A (current row pointer)

.Louter_loop:
    test %r14, %r14
    jz .Ldone

    // Load r[i]
    movsd (%r10), %xmm8         // xmm8 = r[i]

    // Set up inner loop
    mov %rdi, %r13              // r13 = m (column counter)
    mov %r12, %rax              // rax = current row pointer
    mov %r9, %r11               // r11 = p pointer
    mov %rcx, %rbp              // rbp = s pointer

    vxorps %ymm0, %ymm0, %ymm0  // q accumulator = 0

    // Vector loop: process 4 doubles at a time
    jmp .Linner_vec_check
.Linner_vec_loop:
    vmovupd (%rax), %ymm1       // A[i][j]..[j+3]
    vmovupd (%r11), %ymm2       // p[j]..[j+3]
    vmulpd %ymm2, %ymm1, %ymm3  // A*p
    vaddpd %ymm3, %ymm0, %ymm0  // accumulate q

    vbroadcastsd %xmm8, %ymm3   // replicate r[i] to all lanes
    vmulpd %ymm3, %ymm1, %ymm4  // A * r[i]
    vmovupd (%rbp), %ymm5       // load s chunk
    vaddpd %ymm4, %ymm5, %ymm5  // s += A*r[i]
    vmovupd %ymm5, (%rbp)       // store s chunk

    add $32, %rax
    add $32, %r11
    add $32, %rbp
    sub $4, %r13
.Linner_vec_check:
    cmp $4, %r13
    jge .Linner_vec_loop

    // Reduce vector q accumulator to scalar
    vextractf128 $1, %ymm0, %xmm10 // xmm10 = high 128 bits [c,d]
    vmovupd %xmm0, %xmm11          // xmm11 = low 128 bits [a,b]
    vaddpd %xmm10, %xmm11, %xmm10  // xmm10 = [a+c, b+d]
    vshufpd $1, %xmm10, %xmm10, %xmm11 // xmm11 = swapped
    vaddsd %xmm10, %xmm11, %xmm9   // xmm9 = a+b+c+d

    // Scalar remainder loop
    jmp .Linner_scalar_check
.Linner_scalar_loop:
    // q part
    movsd (%rax), %xmm1         // a
    movsd (%r11), %xmm2         // p[j]
    mulsd %xmm2, %xmm1          // a * p[j]
    addsd %xmm1, %xmm9          // q accum

    // s part (reload a)
    movsd (%rax), %xmm1         // a
    mulsd %xmm8, %xmm1          // a * r[i]
    movsd (%rbp), %xmm2         // s[j]
    addsd %xmm2, %xmm1          // s[j] += a*r[i]
    movsd %xmm1, (%rbp)         // store s[j]

    add $8, %rax
    add $8, %r11
    add $8, %rbp
    sub $1, %r13
.Linner_scalar_check:
    test %r13, %r13
    jnz .Linner_scalar_loop

    // Store q[i]
    movsd %xmm9, (%r8)
    add $8, %r8

    // Advance row and r pointers
    add %rbx, %r12              // next row
    add $8, %r10                // next r element
    dec %r14
    jmp .Louter_loop

.Ldone:
    // Epilogue: restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size bicg, .-bicg
