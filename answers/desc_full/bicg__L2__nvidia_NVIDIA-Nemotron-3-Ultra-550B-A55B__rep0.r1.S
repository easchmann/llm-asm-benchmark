.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    movq    8(%rsp), %r10          # r10 = r

    # Save p and s pointers on stack (16 bytes)
    subq    $16, %rsp
    movq    %rcx, (%rsp)           # save s
    movq    %r9, 8(%rsp)           # save p

    # Register assignment:
    # %rdi = m (constant)
    # %rsi = n (loop counter)
    # %rdx = A pointer (advances across row, ends at next row)
    # %rcx = s_work (working pointer into s, reset each row)
    # %r8  = q pointer (advances by 8 each row)
    # %r9  = p_work (working pointer into p, reset each row)
    # %r10 = r pointer (advances by 8 each row)
    # %r11 = vec_count = m/4 (constant)
    # %rax = loop counter (vector then tail)

    movq    %rdi, %r11
    shrq    $2, %r11               # %r11 = m / 4

    # Zero s array (m elements)
    movq    (%rsp), %rcx           # s pointer
    vxorpd  %ymm0, %ymm0, %ymm0    # zero vector
    movq    %rdi, %rax
    shrq    $2, %rax               # vec_count for zeroing
    testq   %rax, %rax
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lzero_vec
.Lzero_tail:
    movq    %rdi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Louter_loop
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero_scalar:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lzero_scalar

    testq   %rsi, %rsi
    jz      .Ldone

.Louter_loop:
    # Load r[i] and broadcast to ymm3
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Zero q accumulator (xmm7)
    vxorpd  %xmm7, %xmm7, %xmm7

    # Initialize working pointers for this row
    movq    (%rsp), %rcx           # s_work = s
    movq    8(%rsp), %r9           # p_work = p
    # A_work is already in %rdx

    # Vector loop
    movq    %r11, %rax
    testq   %rax, %rax
    jz      .Ltail_loop

.Lvector_loop:
    # Load 4 doubles from A and p
    vmovupd (%rdx), %ymm0          # A chunk
    vmovupd (%r9), %ymm1           # p chunk

    # q_acc += horizontal_sum(A * p)
    vmulpd  %ymm1, %ymm0, %ymm2    # ymm2 = A * p
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2    # sum high and low 128 bits
    vhaddpd %xmm2, %xmm2, %xmm2    # horizontal add -> low 64 = sum of 4
    vaddsd  %xmm2, %xmm7, %xmm7    # accumulate into q_acc

    # s += A * r_i
    vmulpd  %ymm3, %ymm0, %ymm5    # ymm5 = A * r_i
    vmovupd (%rcx), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rdx
    addq    $32, %r9
    addq    $32, %rcx

    decq    %rax
    jnz     .Lvector_loop

.Ltail_loop:
    # Tail count = m % 4
    movq    %rdi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lstore_q

.Ltail_loop_body:
    # Load A and p scalars
    vmovsd  (%rdx), %xmm4          # A_ij
    vmovsd  (%r9), %xmm0           # p_j

    # q_acc += A * p
    vmulsd  %xmm0, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7

    # s += A * r_i
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rcx), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)

    # Advance pointers by 8 bytes
    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx

    decq    %rax
    jnz     .Ltail_loop_body

.Lstore_q:
    # Store q[i]
    vmovsd  %xmm7, (%r8)

    # Advance r and q pointers
    addq    $8, %r10
    addq    $8, %r8

    # Next row
    decq    %rsi
    jnz     .Louter_loop

.Ldone:
    # Restore stack
    addq    $16, %rsp
    ret

.size bicg, .-bicg
