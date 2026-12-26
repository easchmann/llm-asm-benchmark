.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before pushing callee-saved registers
    movq    8(%rsp), %r10

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx            # m
    movq    %rsi, %rbp            # n
    movq    %rdx, %r12            # A
    movq    %rcx, %r13            # s
    movq    %r8,  %r14            # q
    movq    %r9,  %r15            # p
    movq    %r10, %rdi            # r (pointer)

    # Precompute stride = m * 8 (bytes per row)
    leaq    (,%rbx,8), %rdx       # stride

    # Compute m_vec = largest multiple of 4 <= m
    movq    %rbx, %r9
    andq    $-4, %r9              # m_vec

    # Zero s array (vectorized)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx
    jmp     .Lzero_vec_check
.Lzero_vec_loop:
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
.Lzero_vec_check:
    cmpq    %r9, %rcx
    jl      .Lzero_vec_loop

    # Zero s array (scalar remainder)
    movq    %r9, %rcx
    jmp     .Lzero_scalar_check
.Lzero_scalar_loop:
    movq    $0, (%r13,%rcx,8)
    incq    %rcx
.Lzero_scalar_check:
    cmpq    %rbx, %rcx
    jl      .Lzero_scalar_loop

    # Initialize outer loop
    movq    %r12, %r11            # row_ptr = A
    xorq    %r8, %r8              # i = 0
    testq   %rbp, %rbp
    jz      .Ldone_outer

.Louter_loop:
    # Load r[i] and broadcast to ymm0
    vmovsd  (%rdi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vxorpd  %ymm4, %ymm4, %ymm4   # zero dot-product accumulator

    # Inner vector loop (j = 0, 4, 8, ..., m_vec-4)
    xorq    %rcx, %rcx
    jmp     .Linner_vec_check
.Linner_vec_loop:
    vmovupd (%r11,%rcx,8), %ymm1      # row segment
    vmovupd (%r15,%rcx,8), %ymm2      # p segment
    vmovupd (%r13,%rcx,8), %ymm3      # s segment
    vmulpd  %ymm0, %ymm1, %ymm5       # ymm5 = ri * row
    vaddpd  %ymm5, %ymm3, %ymm3       # s += ri*row
    vmovupd %ymm3, (%r13,%rcx,8)      # store updated s
    vmulpd  %ymm1, %ymm2, %ymm5       # ymm5 = row * p
    vaddpd  %ymm5, %ymm4, %ymm4       # accumulate dot product
    addq    $4, %rcx
.Linner_vec_check:
    cmpq    %r9, %rcx
    jl      .Linner_vec_loop

    # Scalar cleanup for remaining columns (m_vec .. m-1)
    movq    %rcx, %rax
    jmp     .Linner_scalar_check
.Linner_scalar_loop:
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1              # ri * row
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)      # update s
    movsd   (%r11,%rax,8), %xmm2
    mulsd   (%r15,%rax,8), %xmm2      # row * p
    addsd   %xmm2, %xmm4              # accumulate in low lane of ymm4
    incq    %rax
.Linner_scalar_check:
    cmpq    %rbx, %rax
    jl      .Linner_scalar_loop

    # Horizontal sum of ymm4 -> q[i]
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r8,8)

    # Advance pointers for next row
    addq    %rdx, %r11            # row_ptr += stride
    addq    $8, %rdi              # r_ptr += 8
    incq    %r8                   # i++
    decq    %rbp
    jnz     .Louter_loop

.Ldone_outer:
    # Avoid AVX-SSE transition penalty
    vzeroupper

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
