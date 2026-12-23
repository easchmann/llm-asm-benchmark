.section .text
.globl bicg
.type bicg, @function
bicg:
    # Save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 8th argument (r) is at 40(%rsp) after 4 pushes
    movq    %r9, %r12           # p_base
    movq    %rcx, %r13          # s_base
    movq    40(%rsp), %r14      # r_base
    movq    %rdi, %r15          # m
    shlq    $3, %r15            # m8 = m * 8 (size in bytes)
    movq    %r15, %r9
    andq    $-32, %r9           # vector_limit = m8 & -32 (multiple of 32 bytes)

    # Zero s array (length m)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10          # offset = 0
    testq   %r9, %r9
    jz      1f
0:  vmovupd %ymm0, (%r13, %r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jl      0b
1:  cmpq    %r15, %r10
    jge     2f
0:  vmovsd  %xmm0, (%r13, %r10)
    addq    $8, %r10
    cmpq    %r15, %r10
    jl      0b
2:

    # Outer loop over rows i = 0 .. n-1
    xorq    %r10, %r10          # i = 0
    movq    %rdx, %r11          # A_row_ptr = A_base
outer_loop:
    cmpq    %rsi, %r10
    jge     outer_done

    # Load r[i] and broadcast to ymm1
    vmovsd  (%r14, %r10, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Dot product accumulator
    vxorpd  %ymm2, %ymm2, %ymm2

    # Inner vector loop (step 4 doubles = 32 bytes)
    xorq    %rax, %rax          # byte offset = 0
    testq   %r9, %r9
    jz      inner_vector_done
inner_vector_loop:
    vmovupd (%r11, %rax), %ymm3         # A[i][j:j+4]
    vmovupd (%r12, %rax), %ymm4         # p[j:j+4]
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2         # dot += A * p

    vmovupd (%r13, %rax), %ymm5         # s[j:j+4]
    vmulpd  %ymm3, %ymm1, %ymm6         # A * r[i]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r13, %rax)         # store updated s

    addq    $32, %rax
    cmpq    %r9, %rax
    jl      inner_vector_loop
inner_vector_done:

    # Reduce ymm2 (4 doubles) to scalar for q[i]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %r10, 8)

    # Remainder scalar loop (1-3 elements)
    cmpq    %r15, %rax
    jge     inner_done
inner_scalar_loop:
    vmovsd  (%r11, %rax), %xmm3
    vmovsd  (%r12, %rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%r13, %rax), %xmm5
    vmulsd  %xmm3, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13, %rax)

    addq    $8, %rax
    cmpq    %r15, %rax
    jl      inner_scalar_loop
inner_done:

    # Next row
    addq    %r15, %r11          # A_row_ptr += m8
    incq    %r10                # i++
    jmp     outer_loop

outer_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size bicg, .-bicg
