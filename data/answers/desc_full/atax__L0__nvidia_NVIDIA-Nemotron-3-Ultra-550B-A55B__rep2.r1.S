.section .text
.globl atax
.type atax, @function
atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Move arguments to preserved registers
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # x
    movq    %r8,  %r15        # y
    movq    %r9,  %rbp        # tmp

    # Zero y array (n elements)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %r11        # remaining = n
    xorq    %rax, %rax        # index = 0
.zero_y_vec:
    cmpq    $4, %r11
    jl      .zero_y_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    subq    $4, %r11
    jmp     .zero_y_vec
.zero_y_scalar:
    testq   %r11, %r11
    jz      .zero_y_done
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    decq    %r11
    jmp     .zero_y_scalar
.zero_y_done:

    # Precompute row stride in bytes (n * 8) into %r9
    movq    %r12, %r9
    salq    $3, %r9

    # row_ptr = A
    movq    %r13, %r10

    # Outer loop over i = 0 .. m-1
    testq   %rbx, %rbx
    jz      .outer_done
.outer_loop:
    # Compute dot product: tmp[i] = row_ptr[0..n-1] dot x[0..n-1]
    vxorpd  %ymm1, %ymm1, %ymm1    # accumulator
    movq    %r12, %r11             # remaining = n
    xorq    %rax, %rax             # j = 0
.dot_vec:
    cmpq    $4, %r11
    jl      .dot_scalar
    vmovupd (%r10,%rax,8), %ymm2   # load 4 doubles from row
    vmovupd (%r14,%rax,8), %ymm3   # load 4 doubles from x
    vmulpd  %ymm3, %ymm2, %ymm2    # multiply
    vaddpd  %ymm2, %ymm1, %ymm1    # accumulate
    addq    $4, %rax
    subq    $4, %r11
    jmp     .dot_vec
.dot_scalar:
    testq   %r11, %r11
    jz      .dot_hsum
    vmovsd  (%r10,%rax,8), %xmm2
    vmovsd  (%r14,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1    # add to low 64 bits of ymm1
    incq    %rax
    decq    %r11
    jmp     .dot_scalar
.dot_hsum:
    # Horizontal sum of ymm1 -> scalar in xmm1[63:0]
    vextractf128 $1, %ymm1, %xmm2   # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1     # add high to low
    vhaddpd %xmm1, %xmm1, %xmm1     # horizontal add within 128 bits
    vmovsd  %xmm1, (%rbp)           # store tmp[i]
    addq    $8, %rbp                # advance tmp pointer

    # Update y: y += tmp[i] * row
    vbroadcastsd %xmm1, %ymm2       # broadcast tmp[i] to all lanes
    movq    %r12, %r11              # remaining = n
    xorq    %rax, %rax              # j = 0
.update_y_vec:
    cmpq    $4, %r11
    jl      .update_y_scalar
    vmovupd (%r15,%rax,8), %ymm3    # load y chunk
    vmovupd (%r10,%rax,8), %ymm4    # load row chunk
    vmulpd  %ymm2, %ymm4, %ymm4     # multiply row by tmp[i]
    vaddpd  %ymm4, %ymm3, %ymm3     # add to y
    vmovupd %ymm3, (%r15,%rax,8)    # store y
    addq    $4, %rax
    subq    $4, %r11
    jmp     .update_y_vec
.update_y_scalar:
    testq   %r11, %r11
    jz      .update_y_done
    vmovsd  (%r15,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # multiply by tmp[i]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%rax,8)
    incq    %rax
    decq    %r11
    jmp     .update_y_scalar
.update_y_done:

    # Advance row pointer by row_stride
    addq    %r9, %r10

    # Decrement m counter and loop
    decq    %rbx
    jnz     .outer_loop
.outer_done:

    # Clean up AVX state
    vzeroupper

    # Restore callee-saved registers and return
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
