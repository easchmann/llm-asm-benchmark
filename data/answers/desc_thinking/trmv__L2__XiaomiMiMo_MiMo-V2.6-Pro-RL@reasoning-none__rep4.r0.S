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
    
    // Move arguments to preserved registers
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
    
    // accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    
    // Process full 4-element blocks (32 bytes)
    movq %rdx, %rcx
    shrq $2, %rcx
    andq $3, %rdx
    
    testq %rcx, %rcx
    jz .skip_full_chunks

.full_chunk_loop:
    vmovupd (%rax), %ymm1
    vmovupd (%r13), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    
    addq $32, %rax
    addq $32, %r13
    decq %rcx
    jnz .full_chunk_loop

.skip_full_chunks:
    testq %rdx, %rdx
    jz .reduce
    
    cmpq $2, %rdx
    jl .handle_one
    
    vmovupd (%rax), %xmm1
    vmovupd (%r13), %xmm2
    vmulpd %xmm1, %xmm2, %xmm3
    vaddpd %xmm0, %xmm3, %xmm0
    
    addq $16, %rax
    addq $16, %r13
    subq $2, %rdx
    
    testq %rdx, %rdx
    jz .reduce

.handle_one:
    vmovsd (%rax), %xmm1
    vmovsd (%r13), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0

.reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    vmovsd %xmm0, (%r12)
    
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
