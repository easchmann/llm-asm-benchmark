.text
.globl trmv
trmv:
    .cfi_startproc
    pushq %rbp
    .cfi_def_cfa_offset 16
    movq %rsp, %rbp
    .cfi_offset %rbp, -16

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    .cfi_offset %rbx, -24
    .cfi_offset %r12, -32
    .cfi_offset %r13, -40
    .cfi_offset %r14, -48
    .cfi_offset %r15, -56

    // Arguments (System V):
    //   rdi = n, rsi = L, rdx = x, rcx = y
    movq %rdi, %r8      // n
    movq %rsi, %r9      // L
    movq %rdx, %r10     // x
    movq %rcx, %r11     // y

    testq %r8, %r8
    jle .exit

    xorq %rbx, %rbx     // i = 0

.row_loop:
    cmpq %r8, %rbx
    jge .exit

    // y_ptr = y + i*8
    leaq (%r11, %rbx, 8), %r12

    // x_ptr = x
    movq %r10, %r13

    // L_ptr = L + (i*n)*8
    movq %rbx, %rax
    imulq %r8, %rax
    salq $3, %rax
    addq %r9, %rax

    // len = i + 1
    leaq 1(%rbx), %rdx

    // vector accumulator (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0
    // scalar accumulator for tails
    vxorpd %xmm3, %xmm3, %xmm3

    // Process full 4-element blocks
    movq %rdx, %rcx
    shrq $2, %rcx
    andq $3, %rdx           // remain = len % 4

    testq %rcx, %rcx
    jz .skip_full_chunks

.full_chunk_loop:
    vmovupd (%rax), %ymm1
    vmovupd (%r13), %ymm2
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq $32, %rax
    addq $32, %r13
    decq %rcx
    jnz .full_chunk_loop

.skip_full_chunks:
    // remain in %rdx (0..3)
    testq %rdx, %rdx
    jz .reduce

    cmpq $2, %rdx
    jl .handle_one

    // handle 2 elements
    vmovupd (%rax), %xmm1
    vmovupd (%r13), %xmm2
    vmulpd %xmm1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3     // add element 0 to scalar accumulator
    vpermilpd $1, %xmm4, %xmm5     // swap elements within xmm4
    vaddsd %xmm5, %xmm3, %xmm3     // add element 1 to scalar accumulator

    addq $16, %rax
    addq $16, %r13
    subq $2, %rdx

    testq %rdx, %rdx
    jz .reduce

.handle_one:
    vmovsd (%rax), %xmm1
    vmovsd (%r13), %xmm2
    vmulsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

.reduce:
    // fold vector accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     // xmm0[0..1] = sum of halves
    vaddsd %xmm3, %xmm0, %xmm3     // xmm3[0] = scalar_part + vec_low
    vpermilpd $1, %xmm0, %xmm2     // swap
    vaddsd %xmm2, %xmm3, %xmm3     // final sum in xmm3[0]

    vmovsd %xmm3, (%r12)

    incq %rbx
    jmp .row_loop

.exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    .cfi_def_cfa %rsp, 8

    ret
    .cfi_endproc
