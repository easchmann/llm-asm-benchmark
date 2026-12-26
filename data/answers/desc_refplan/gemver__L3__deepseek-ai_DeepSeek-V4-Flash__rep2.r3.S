.globl gemver
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r12          # u1
    movq    %rcx, %rbx          # v1
    movq    %r8,  %r10          # u2
    movq    %r9,  %r15          # v2

    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # w, x, y, z from stack
    movq    8(%rbp), %r11       # w
    movq    16(%rbp), %r9       # x
    movq    24(%rbp), %rdx      # y
    movq    32(%rbp), %rcx      # z

    # Step 1: A += u1 * v1^T + u2 * v2^T
    xorq    %r8, %r8            # i = 0
.L_outer_row:
    cmpq    %r14, %r8
    jge     .L_outer_done

    vbroadcastsd (%r12,%r8,8), %ymm0   # u1[i]
    vbroadcastsd (%r10,%r8,8), %ymm1   # u2[i]

    leaq    (%r13,%r8,8), %rsi         # row i of A
    movq    %r14, %rax                 # remaining columns = n
    movq    %rbx, %rdi                 # v1
    movq    %r15, %r10                 # v2 (overwrite u2 pointer, no longer needed)

.L_inner_vec:
    cmpq    $4, %rax
    jl      .L_inner_scalar

    vmovupd  (%rsi), %ymm2
    vmovupd  (%rdi), %ymm3            # v1[j..j+3]
    vmovupd  (%r10), %ymm4            # v2[j..j+3]
    vmulpd   %ymm3, %ymm0, %ymm5
    vmulpd   %ymm4, %ymm1, %ymm6
    vaddpd   %ymm6, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm2, %ymm2
    vmovupd  %ymm2, (%rsi)

    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r10
    subq    $4, %rax
    jmp     .L_inner_vec

.L_inner_scalar:
    testq   %rax, %rax
    jz      .L_inner_done
.L_inner_scalar_loop:
    movsd   (%rdi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r10), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    addsd   (%rsi), %xmm2
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r10
    decq    %rax
    jnz     .L_inner_scalar_loop
.L_inner_done:

    incq    %r8
    jmp     .L_outer_row
.L_outer_done:

    # Step 2: x += beta * A^T y
    xorq    %r8, %r8            # r = 0
.L_at_row:
    cmpq    %r14, %r8
    jge     .L_at_done

    movsd   (%rdx,%r8,8), %xmm0
    mulsd   %xmm9, %xmm0          # beta * y[r]
    vbroadcastsd %xmm0, %ymm0

    leaq    (%r13,%r8,8), %rsi    # A + r*n
    xorq    %rax, %rax            # c = 0
.L_at_col_vec:
    cmpq    $4, %rax
    jl      .L_at_scalar

    vmovupd  (%rsi), %ymm2
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  (%r9,%rax,8), %ymm3
    vaddpd   %ymm3, %ymm2, %ymm2
    vmovupd  %ymm2, (%r9,%rax,8)

    addq    $32, %rsi
    addq    $4, %rax
    jmp     .L_at_col_vec

.L_at_scalar:
    cmpq    %r14, %rax
    jge     .L_at_row_next
.L_at_scalar_loop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r9,%rax,8), %xmm2
    movsd   %xmm2, (%r9,%rax,8)
    addq    $8, %rsi
    incq    %rax
    cmpq    %r14, %rax
    jl      .L_at_scalar_loop
.L_at_row_next:
    incq    %r8
    jmp     .L_at_row
.L_at_done:

    # Step 3: x += z
    xorq    %rsi, %rsi
.L_addz_vec:
    cmpq    $4, %rsi
    jl      .L_addz_scalar
    vmovupd  (%r9,%rsi,8), %ymm0
    vmovupd  (%rcx,%rsi,8), %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .L_addz_vec
.L_addz_scalar:
    cmpq    %r14, %rsi
    jge     .L_addz_done
.L_addz_scalar_loop:
    movsd   (%rcx,%rsi,8), %xmm0
    addsd   (%r9,%rsi,8), %xmm0
    movsd   %xmm0, (%r9,%rsi,8)
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .L_addz_scalar_loop
.L_addz_done:

    # Step 4: w += alpha * A * x
    xorq    %r8, %r8            # i = 0
.L_Ax_row:
    cmpq    %r14, %r8
    jge     .L_Ax_done

    leaq    (%r13,%r8,8), %rsi  # A + i*n
    vxorpd  %ymm7, %ymm7, %ymm7
    xorq    %rax, %rax
.L_Ax_col_vec:
    cmpq    $4, %rax
    jl      .L_Ax_scalar
    vmovupd  (%rsi), %ymm0
    vmovupd  (%r9,%rax,8), %ymm1
    vmulpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm7, %ymm7
    addq    $32, %rsi
    addq    $4, %rax
    jmp     .L_Ax_col_vec

.L_Ax_scalar:
    cmpq    %r14, %rax
    jge     .L_Ax_reduce
.L_Ax_scalar_loop:
    movsd   (%rsi), %xmm0
    mulsd   (%r9,%rax,8), %xmm0
    addsd   %xmm0, %xmm7
    addq    $8, %rsi
    incq    %rax
    cmpq    %r14, %rax
    jl      .L_Ax_scalar_loop

.L_Ax_reduce:
    vextractf128 $1, %ymm7, %xmm0
    vaddpd  %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovddup %xmm7, %xmm7

    vmovapd %xmm8, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%r11,%r8,8), %xmm0
    movsd   %xmm0, (%r11,%r8,8)

    incq    %r8
    jmp     .L_Ax_row
.L_Ax_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
