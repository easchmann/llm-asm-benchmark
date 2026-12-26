.section .text
.global cholesky
.type cholesky, @function
cholesky:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: n in %rdi, A in %rsi
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A (base pointer)
    movq    %r12, %r11
    shlq    $3, %r11            # r11 = n * 8 (row stride in bytes)

    xorq    %r14, %r14          # r14 = j (column index)
    movq    %r13, %r15          # r15 = row_j = A + j * n * 8 (starts at A)

.L_outer_loop:
    cmpq    %r12, %r14          # compare j and n
    jge     .L_success          # if j >= n, done

    # Compute dot product of row_j[0..j-1] with itself
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = vector sum (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3     # xmm3 = scalar remainder sum
    xorq    %rax, %rax              # k = 0
    testq   %r14, %r14
    jz      .L_diag_hadd            # if j == 0, skip vector loop

    movq    %r14, %rcx
    shrq    $2, %rcx                # rcx = j / 4
    jz      .L_diag_remainder

.L_diag_vec_loop:
    vmovupd (%r15,%rax,8), %ymm1    # load 4 doubles from row_j[k]
    vmulpd  %ymm1, %ymm1, %ymm1     # square
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rax
    decq    %rcx
    jnz     .L_diag_vec_loop

.L_diag_remainder:
    movq    %r14, %rcx
    andq    $3, %rcx                # rcx = j % 4
    jz      .L_diag_hadd
.L_diag_rem_loop:
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $1, %rax
    decq    %rcx
    jnz     .L_diag_rem_loop

.L_diag_hadd:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 elements
    vaddsd  %xmm3, %xmm0, %xmm0     # add remainder

    # d = A[j][j] - sum
    leaq    (%r15,%r14,8), %rax     # address of A[j][j]
    vmovsd  (%rax), %xmm1           # load A[j][j]
    vsubsd  %xmm0, %xmm1, %xmm1     # xmm1 = d

    # Check if d > 0
    vxorpd  %xmm2, %xmm2, %xmm2     # xmm2 = 0.0
    vucomisd %xmm2, %xmm1           # compare d (xmm1) with 0 (xmm2)
    jbe     .L_fail                 # if d <= 0 (or NaN), fail

    # sqrt(d)
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)           # store sqrt(d) to A[j][j]
    vmovapd %xmm1, %xmm4            # save sqrt(d) for division

    # Inner loop over i = j+1 .. n-1
    movq    %r14, %rbx
    incq    %rbx                    # i = j+1
    cmpq    %rbx, %r12
    jle     .L_outer_next           # if j+1 >= n, no inner loop

    # row_i = row_j + n*8
    leaq    (%r15,%r11), %rdi       # rdi = row_i (byte pointer)

.L_inner_loop:
    # Dot product of row_i[0..j-1] and row_j[0..j-1]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm3, %xmm3, %xmm3
    xorq    %rax, %rax
    testq   %r14, %r14
    jz      .L_inner_hadd

    movq    %r14, %rcx
    shrq    $2, %rcx
    jz      .L_inner_remainder

.L_inner_vec_loop:
    vmovupd (%r15,%rax,8), %ymm1    # row_j[k]
    vmovupd (%rdi,%rax,8), %ymm2    # row_i[k]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    decq    %rcx
    jnz     .L_inner_vec_loop

.L_inner_remainder:
    movq    %r14, %rcx
    andq    $3, %rcx
    jz      .L_inner_hadd
.L_inner_rem_loop:
    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $1, %rax
    decq    %rcx
    jnz     .L_inner_rem_loop

.L_inner_hadd:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0     # xmm0 = dot product

    # tmp = A[i][j] - dot
    leaq    (%rdi,%r14,8), %rax     # address of A[i][j]
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    # divide by sqrt(d) (xmm4)
    vdivsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)           # store updated A[i][j]

    # Next row
    addq    %r11, %rdi              # row_i += n*8
    incq    %rbx
    cmpq    %rbx, %r12
    jl      .L_inner_loop

.L_outer_next:
    addq    %r11, %r15              # row_j += n*8
    incq    %r14
    jmp     .L_outer_loop

.L_fail:
    movq    %r14, %rax
    incq    %rax                    # return j+1 (1-indexed)
    jmp     .L_return

.L_success:
    xorq    %rax, %rax              # return 0

.L_return:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
