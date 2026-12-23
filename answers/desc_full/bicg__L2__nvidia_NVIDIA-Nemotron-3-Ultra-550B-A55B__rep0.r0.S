.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before saving callee-saved registers
    movq    8(%rsp), %r10          # r10 = r

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Register assignment:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, %r10 = r
    # %rbx = m8 = m*8 (bytes per row)
    # %r11 = current A pointer (starts at A, advances across rows)
    # %r12 = current r pointer (advances by 8 each row)
    # %r13 = current q pointer (advances by 8 each row)
    # %r10 = vec_count = m/4 (constant)
    # %r8  = inner loop counter (vector then tail)
    # %rax = p_ptr (working pointer into p)
    # %rdx = s_ptr (working pointer into s)

    movq    %rdi, %rbx
    shlq    $3, %rbx               # %rbx = m * 8
    movq    %rdx, %r11             # %r11 = A (current row pointer)
    movq    %r10, %r12             # %r12 = r pointer
    movq    %r8, %r13              # %r13 = q pointer
    movq    %rdi, %r10
    shrq    $2, %r10               # %r10 = m / 4 (number of full vectors per row)

    testq   %rsi, %rsi
    jz      .Ldone

.Louter_loop:
    # Load r[i] and broadcast to ymm3
    vmovsd  (%r12), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Zero q accumulator (ymm2)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Initialize p_ptr and s_ptr to start of arrays
    movq    %r9, %rax              # %rax = p_ptr
    movq    %rcx, %rdx             # %rdx = s_ptr

    # Vector loop counter
    movq    %r10, %r8
    testq   %r8, %r8
    jz      .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles from A, p
    vmovupd (%r11), %ymm0
    vmovupd (%rax), %ymm1

    # q_acc += A * p
    vmulpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s += A * r_i
    vmulpd  %ymm3, %ymm0, %ymm5
    vmovupd (%rdx), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r11
    addq    $32, %rax
    addq    $32, %rdx

    decq    %r8
    jnz     .Lvector_loop

.Lscalar_loop:
    # Tail count = m % 4
    movq    %rdi, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Lhorizontal_sum

.Lscalar_loop_body:
    # q_acc += A * p (scalar)
    vmovsd  (%r11), %xmm0
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    # s += A * r_i (scalar)
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    # Advance pointers by 8 bytes
    addq    $8, %r11
    addq    $8, %rax
    addq    $8, %rdx

    decq    %r8
    jnz     .Lscalar_loop_body

.Lhorizontal_sum:
    # Horizontal sum of ymm2 -> xmm2
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13)

    # Advance r and q pointers
    addq    $8, %r12
    addq    $8, %r13

    # Next row
    decq    %rsi
    jnz     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
