    .text
    .globl spmv
    .type spmv, @function
spmv:
    // Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    // Load arguments
    mov %rdi, %r12           // nrows
    mov %rdx, %rbx           // rowptr
    mov %rcx, %r13           // col
    mov %r8, %r14            // val
    mov %r9, %r15            // x
    mov 56(%rsp), %rbp       // y (on stack, adjusted for pushes)

    // If nrows <= 0, return
    test %r12, %r12
    jle .Ldone

    xor %edi, %edi           // i = 0

.Lrow_loop:
    // start = rowptr[i], end = rowptr[i+1]
    mov (%rbx, %rdi, 8), %rax   // start
    mov 8(%rbx, %rdi, 8), %r11  // end
    sub %rax, %r11              // count = end - start

    // scalar sum = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    // vector accumulator = [0,0,0,0]
    vxorpd %ymm5, %ymm5, %ymm5

    // If count < 4, process fully scalar
    cmp $4, %r11
    jl .Ltail_row

    // Prepare to process 4 elements at a time
    mov %r11, %r9
    and $-4, %r9            // r9 = count - (count % 4)
    add %rax, %r9           // r9 = end4 (start + 4 * floor(count/4))

.L4loop:
    // Load 4 vals and 4 column indices
    vmovupd (%r14, %rax, 8), %ymm0
    vmovdqu (%r13, %rax, 8), %ymm1   // 4 longs (column indices)

    // Set gather mask (all ones)
    vpcmpeqq %ymm2, %ymm2, %ymm2
    vmovdqa %ymm2, %ymm3

    // Gather x[col[k]..col[k+3]]
    vgatherqpd %ymm1, (%r15, %ymm1, 8), %ymm3

    // Multiply and accumulate
    vmulpd %ymm0, %ymm3, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5

    add $4, %rax
    cmp %rax, %r9
    jne .L4loop

    // Reduce ymm5 to scalar sum in xmm0
    vextractf128 $1, %ymm5, %xmm1
    vaddpd %xmm1, %xmm5, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    // remaining = count % 4
    mov %r11, %r9
    and $3, %r9
    jmp .Ltail_entry

.Ltail_row:
    // count < 4
    mov %r11, %r9           // remaining = count
    // rax already = start

.Ltail_entry:
    // Process remaining elements (0..3) scalar
    test %r9, %r9
    jle .Lstore_result
.Ltail_loop:
    mov (%r13, %rax, 8), %rcx       // col[k]
    movsd (%r15, %rcx, 8), %xmm1    // x[col[k]]
    movsd (%r14, %rax, 8), %xmm2    // val[k]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %r9
    jnz .Ltail_loop

.Lstore_result:
    movsd %xmm0, (%rbp, %rdi, 8)    // y[i] = sum
    inc %rdi
    cmp %rdi, %r12
    jne .Lrow_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spmv, .-spmv
