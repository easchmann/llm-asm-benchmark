    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp           # align stack to 16 bytes

    movq    %rdi, %r14         # m
    movq    %rsi, %r15         # n
    movq    %rdx, %rbx         # A
    movq    %rcx, %r12         # x
    movq    %r8,  %r13         # y
    movq    %r9,  %r11         # tmp

    # Initialize y[0..n-1] = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
init_y_loop:
    cmpq    %r15, %rax
    jge     init_y_done
    # Process up to 4 elements at a time
    movq    %r15, %r10
    subq    %rax, %r10
    cmpq    $4, %r10
    jl      init_y_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     init_y_loop
init_y_scalar:
    cmpq    %r15, %rax
    jge     init_y_done
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     init_y_scalar
init_y_done:

    # Main loop over i = 0..m-1
    xorq    %rcx, %rcx         # i
outer_loop:
    cmpq    %r14, %rcx
    jge     done

    # Compute row pointer: A + i*n
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %r8  # row_ptr (we saved original y in r13)

    # Compute tmp[i] = sum(A[i*n+j] * x[j])  for j=0..n-1
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator
    xorq    %rax, %rax            # j
inner_sum:
    cmpq    %r15, %rax
    jge     sum_done

    # Handle 4 elements at a time
    movq    %r15, %r10
    subq    %rax, %r10
    cmpq    $4, %r10
    jl      sum_scalar
    vmovupd (%r8,%rax,8), %ymm3   # A[i*n+j..j+3]
    vmovupd (%r12,%rax,8), %ymm4   # x[j..j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2
    addq    $4, %rax
    jmp     inner_sum

sum_scalar:
    cmpq    %r15, %rax
    jge     sum_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r12,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     sum_scalar

sum_done:
    # Horizontal add ymm2 -> scalar tmp[i]
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rcx,8)   # tmp[i]

    # Update y[j] += A[i*n+j] * tmp[i]
    vbroadcastsd (%r11,%rcx,8), %ymm6   # tmp[i] broadcast
    xorq    %rax, %rax            # j
inner_y:
    cmpq    %r15, %rax
    jge     next_i

    movq    %r15, %r10
    subq    %rax, %r10
    cmpq    $4, %r10
    jl      y_scalar
    vmovupd (%r8,%rax,8), %ymm7
    vmovupd (%r13,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm6, %ymm8
    vmovupd %ymm8, (%r13,%rax,8)
    addq    $4, %rax
    jmp     inner_y

y_scalar:
    cmpq    %r15, %rax
    jge     next_i
    vmovsd  (%r8,%rax,8), %xmm7
    vmovsd  (%r13,%rax,8), %xmm8
    vfmadd231sd %xmm7, %xmm6, %xmm8
    vmovsd  %xmm8, (%r13,%rax,8)
    incq    %rax
    jmp     y_scalar

next_i:
    incq    %rcx
    jmp     outer_loop

done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size atax, .-atax
