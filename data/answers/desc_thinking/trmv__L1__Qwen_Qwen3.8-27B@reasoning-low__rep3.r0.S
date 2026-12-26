    .text
    .globl trmv

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8         # n
    movq    %rsi, %r9         # L
    movq    %rdx, %r10        # x
    movq    %rcx, %r11        # y
    xorl    %r12d, %r12d      # i = 0

.Lrow_loop:
    # Compute start of row i in L: &L[i*n]
    movq    %r12, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    leaq    (%r9, %rax), %rbx    # rbx = &L[i*n]

    # count = i + 1
    leaq    1(%r12), %rcx        # rcx = i + 1

    # full = count / 8, rem = count % 8
    movq    %rcx, %r15
    shrq    $3, %r15             # r15 = number of full 8-element chunks
    andq    $7, %rcx             # rcx = remainder (0..7)

    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Pointers for SIMD loop
    movq    %rbx, %r13           # r13 = ptr into L row
    movq    %r10, %r14           # r14 = ptr into x

    # SIMD loop: process 8 doubles at a time
.Lsimd_loop:
    testq   %r15, %r15
    je      .Lsimd_done
    vmovupd (%r13), %ymm2
    vmovupd (%r14), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $64, %r13
    addq    $64, %r14
    decq    %r15
    jmp     .Lsimd_loop

.Lsimd_done:
    # Horizontal sum of ymm0 into xmm0 (all lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vpshufd  $0x71, %xmm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vpshufd  $0x4e, %xmm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0

    # Tail: process rcx remaining elements (0..7) with scalar ops
.Ltail_loop:
    testq   %rcx, %rcx
    je      .Ltail_done
    movsd   (%r13), %xmm1
    addq    $8, %r13
    movsd   (%r14), %xmm2
    addq    $8, %r14
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    decq    %rcx
    jmp     .Ltail_loop

.Ltail_done:
    # Store result to y[i]
    movsd   %xmm0, (%r11, %r12, 8)

    # Advance to next row
    incq    %r12
    cmpq    %r8, %r12
    jl      .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
