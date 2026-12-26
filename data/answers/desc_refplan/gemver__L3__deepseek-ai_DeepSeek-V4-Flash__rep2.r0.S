.globl gemver
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r12          # u1
    movq    %rcx, %rbx          # v1
    movq    %r8,  %rax          # u2 (save)
    movq    %r9,  %r15          # v2 (save)

    movapd  %xmm0, %xmm8        # alpha
    movapd  %xmm1, %xmm9        # beta

    # load w, x, y, z from stack
    movq    48(%rbp), %r10      # w
    movq    56(%rbp), %r11      # x
    movq    64(%rbp), %rbx      # y
    movq    72(%rbp), %r12      # z

    # combined outer update: 
    #  for each row i, A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r8, %r8            # i = 0
L_outer_row:
    cmpq    %r14, %r8
    jge     L_outer_done

    # load u1[i], u2[i]
    movsd   (%r12,%r8,8), %xmm0
    movsd   (%rax,%r8,8), %xmm1
    shufpd  $0, %xmm0, %xmm0
    shufpd  $0, %xmm1, %xmm1
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    movq    %r14, %rcx          # n
    leaq    (%r13,%r8,8), %r15   # A + i*n
L_inner_col_vec:
    cmpq    $4, %rcx
    jl      L_inner_scalar

    vmovupd  (%r15), %ymm2
    vmovupd  (%rbx), %ymm3      # v1[j]
    vmovupd  (%r9), %ymm4        # v2[j]
    vmulpd   %ymm3, %ymm0, %ymm5
    vmulpd   %ymm4, %ymm1, %ymm6
    vaddpd   %ymm6, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm2, %ymm2
    vmovupd  %ymm2, (%r15)

    addq    $32, %r15
    addq    $32, %rbx
    addq    $32, %r9
    subq    $4, %rcx
    jmp     L_inner_col_vec

L_inner_scalar:
    testq   %rcx, %rcx
    jz      L_inner_done
L_inner_scalar_loop:
    movsd   (%rbx), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r9), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    addsd   (%r15), %xmm2
    movsd   %xmm2, (%r15)
    addq    $8, %r15
    addq    $8, %rbx
    addq    $8, %r9
    decq    %rcx
    jnz     L_inner_scalar_loop
L_inner_done:

    # restore pointers for next row
    movq    %r14, %rcx
    shrq    $2, %rcx
    shlq    $5, %rcx
    leaq    (%rbp), %rdx
    # These are not needed to advance, because outer uses r13.

    incq    %r8
    jmp     L_outer_row
L_outer_done:

    # now step 2: x += beta * A^T y
    xorq    %r8, %r8            # r = 0
L_at_row:
    cmpq    %r14, %r8
    jge     L_at_done

    movsd   (%rbx,%r8,8), %xmm0
    mulsd   %xmm9, %xmm0          # beta * y[r]
    shufpd  $0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    leaq    (%r13,%r8,8), %r15   # A + r*n
    xorq    %rcx, %rcx           # c = 0
L_at_col_vec:
    cmpq    $4, %rcx
    jl      L_at_scalar

    vmovupd  (%r15), %ymm2       # A[r][c]
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  (%r11,%rcx,8), %ymm3  # x[c]
    vaddpd   %ymm3, %ymm2, %ymm2
    vmovupd  %ymm2, (%r11,%rcx,8)

    addq    $32, %r15
    addq    $4, %rcx
    jmp     L_at_col_vec

L_at_scalar:
    cmpq    %r14, %rcx
    jge     L_at_row_next
L_at_scalar_loop:
    movsd   (%r15), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r11,%rcx,8), %xmm2
    movsd   %xmm2, (%r11,%rcx,8)
    addq    $8, %r15
    incq    %rcx
    cmpq    %r14, %rcx
    jl      L_at_scalar_loop
L_at_row_next:
    incq    %r8
    jmp     L_at_row
L_at_done:

    # step 3: x += z
    xorq    %rcx, %rcx
L_addz_vec:
    cmpq    $4, %rcx
    jl      L_addz_scalar
    vmovupd  (%r11,%rcx,8), %ymm0
    vmovupd  (%r12,%rcx,8), %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     L_addz_vec
L_addz_scalar:
    cmpq    %r14, %rcx
    jge     L_addz_done
L_addz_scalar_loop:
    movsd   (%r12,%rcx,8), %xmm0
    addsd   (%r11,%rcx,8), %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    cmpq    %r14, %rcx
    jl      L_addz_scalar_loop
L_addz_done:

    # step 4: w += alpha * A * x
    xorq    %r8, %r8            # i = 0
L_Ax_row:
    cmpq    %r14, %r8
    jge     L_Ax_done

    leaq    (%r13,%r8,8), %r15  # A + i*n

    vxorpd  %ymm7, %ymm7, %ymm7   # sum = 0
    xorq    %rcx, %rcx
L_Ax_col_vec:
    cmpq    $4, %rcx
    jl      L_Ax_scalar
    vmovupd  (%r15), %ymm0
    vmovupd  (%r11,%rcx,8), %ymm1
    vmulpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm7, %ymm7
    addq    $32, %r15
    addq    $4, %rcx
    jmp     L_Ax_col_vec

L_Ax_scalar:
    cmpq    %r14, %rcx
    jge     L_Ax_reduce
L_Ax_scalar_loop:
    movsd   (%r15), %xmm0
    mulsd   (%r11,%rcx,8), %xmm0
    addsd   %xmm0, %xmm7
    addq    $8, %r15
    incq    %rcx
    cmpq    %r14, %rcx
    jl      L_Ax_scalar_loop
L_Ax_reduce:
    # horizontal sum of ymm7
    vextractf128 $1, %ymm7, %xmm0
    vaddpd  %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovddup %xmm7, %xmm7       # full scalar sum

    vmovsd  %xmm8, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%r10,%r8,8), %xmm0
    movsd   %xmm0, (%r10,%r8,8)

    incq    %r8
    jmp     L_Ax_row
L_Ax_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
